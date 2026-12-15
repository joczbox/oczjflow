# Session token contract

How per-org workspaces authenticate to git hosts without putting tokens in
remote URLs. Two independent contracts live side by side:

| Host | CLI helper | env file | session-env block |
|---|---|---|---|
| github.com | `gh auth git-credential` | `tmp/gh.env` (`GH_TOKEN`) | `GH_CONFIG_DIR` + legacy block |
| Gitea/Forgejo | `fj-git-credential` | `tmp/fj.env` (`FJ_TOKEN`, optional `FJ_USER`) | `*.env` loop |

Both are opt-in per org, created by `oczjflow init`/`scaffold`, and neither
writes a token. Tokens live mode 600 under `<org-root>/.opencode/tmp/`, which
is never committed.

## Session env

The generated `session-env.sh` sources every `tmp/*.env` file:

```sh
for f in "$ORG"/.opencode/tmp/*.env; do
  [ -f "$f" ] || continue
  set -a
  . "$f"
  set +a
done
```

`gh.env` keeps working: it is picked up by the loop. `GH_TOKEN` reaches every
consumer in the session (gh CLI, git credential helper via `gh`, scripts).
Rotation is a file overwrite; new shells see it, existing shells see it on
the next source.

## GitHub wiring

Unchanged from before:

```ini
[credential "https://github.com"]
	helper = !/usr/bin/gh auth git-credential
```

Git asks helpers in longest-prefix order by host; `gh` answers for any
github.com remote using `GH_TOKEN`.

## Forgejo wiring

One helper per host, installed into `<org-root>/.opencode/scripts/` by
scaffold:

```sh
git config --global credential.https://<forgejo-host>.helper \
  '!<org-root>/.opencode/scripts/fj-git-credential'
```

The helper speaks the git credential protocol. Given `stdin`:

```
protocol=https
host=<forgejo-host>
path=<owner>/<repo>
```

it prints exactly:

```
username=<user-from-env-file>
password=<token-from-env-file>
```

or exits non-zero with no output (git then falls back to the next helper or
prompts interactively).

Selection inside the helper: `<org>/.opencode/tmp/fj-<owner>.env` if it
exists, else `<org>/.opencode/tmp/fj.env`. `FJ_USER` overrides the printed
username (default `fj`).

### Per-remote binding on a multi-remote clone

One clone, several remotes — different hosts or different accounts on one
host:

```
origin         https://github.com/<upstream>/<repo>      # gh, GH_TOKEN
upstream-fork  https://github.com/<you>/<repo>           # gh, GH_TOKEN (same account)
gitlab-org     https://gitlab.com/<org>/<repo>           # (unsupported here; own helper)
forgejo-app    https://<forgejo-host>/<mirror-org>/<repo> # fj.env
forgejo-mine   https://<forgejo-host>/<my-user>/<repo>    # fj-<my-user>.env
localprivate   /path/to/bare.git                         # no auth
```

Longest-prefix matching plus per-path selection in the helper means one
`credential.https://<forgejo-host>.helper` line covers every remote on that
host, with per-owner env files overriding the default per remote. No token
ever appears in a remote URL, `.git/config`, `.gitconfig`, or process args.

`git ls-remote` / `git push --dry-run -v` with `GIT_TRACE=2` (or
`git credential fill`) shows which helper answered without printing the
token.

### Token file format

```
FJ_TOKEN=<token>
FJ_USER=<username>   # optional; defaults to "fj"
```

Create once:

```sh
( umask 077; printf 'FJ_TOKEN=%s\n' '<token>' > <org-root>/.opencode/tmp/fj.env )
```

Rotation = overwrite the file. The helper re-reads it on every git
invocation, so no restart or re-source is needed for git itself (long-lived
shells pick up `FJ_TOKEN` on their next `session-env.sh` source).

A per-remote override file `<org-root>/.opencode/tmp/fj-<owner>.env` has the
same format and shadows `fj.env` for that owner.

## Sandbox injection

Sandboxes never bake tokens. The forgejo provider injects `FJ_TOKEN` into the
sandbox environment at create time (same shape as the hosted-inference
provider); the toolkit image ships `fj-git-credential` for in-sandbox git
credential resolution, wired the same way as on the host.

Anonymous reads (API, `git ls-remote`) work with no token. Push requires the
provider/injection path — the base egress policy is not widened for this
feature. The internal HTTP service route (cluster-local) is the only
sanctioned reachability for private, split-horizon forgejo instances; public
hostnames that resolve to private addresses cannot be staged by the sandbox
policy-DNS path and are rejected (`policy_dns_no_valid_address`).

## Failure modes

- Helper exits non-zero, no output: git falls back to its default
  (interactive prompt or failure). Nothing about a token is printed.
- Empty `fj.env` / missing file with a forgejo remote: same as above; no
  silent anonymous downgrade for pushes.
- Malformed env file: the session script aborts loudly on source (existing
  behavior for `gh.env`, unchanged).
- Token in a remote URL instead of the helper: works, but every
  `git remote -v`, every log line, and every agent transcript leaks it.
  Don't; add the helper instead.

## Related

- `docs/privacy.md` — the org's publication/sanitization policy.
- `specs/002-worktree-scoped-sessions` — session scaffolding in worktrees.
- OpenSpec change `2026-12-15-forgejo-token-contract` — the spec and
  implementation plan this doc accompanies.
