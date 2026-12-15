# Design: Forgejo token contract

Date: 2026-12-15
Related: `proposal.md` (same directory), `specs/forgejo-token-contract/spec.md`

## 1. Problem statement

Pods/clones need write access to a self-hosted Gitea/Forgejo. The existing
GitHub contract already solved the equivalent problem for github.com with two
pieces: (a) a session env file sourcing `GH_TOKEN`, (b) a host-scoped git
credential helper that sources the token from the environment. Two gaps made it
unusable for Forgejo: the helper is GitHub-CLI-specific (`gh auth
git-credential`), and the session scaffold only ever sources `gh.env`.
Separately, a single clone carrying several remotes (upstream, fork, local
bare, self-hosted mirror) has no per-remote token binding on any host.

Git's credential machinery already supports per-remote binding through
longest-prefix URL matching (identical semantics to `http.<url>.*`):
`credential.https://host.example.com.helper` covers the host, and
`credential.https://host.example.com/path/.helper` wins for that path.

## 2. Design

### 2.1 Token storage (unchanged pattern)

Per-org, per-session, file-backed:

```
<org-root>/.opencode/tmp/gh.env            # existing, GH_TOKEN (unchanged)
<org-root>/.opencode/tmp/fj.env            # new, FJ_TOKEN (mode 600)
<org-root>/.opencode/tmp/fj-<name>.env     # new, per-remote override (mode 600)
```

`<name>` is a caller-selected label (e.g. the fork's owner segment). Names are
alnum-dash, at most 32 chars. All three are created by the user once, mode
600, inside the git-ignored `.opencode/tmp/`.

### 2.2 Session env sourcing (generalized)

The generated `session-env.sh` replaces the single `gh.env` block with:

```sh
# Source every token env file for this session (mode 600 expected).
for f in "$ORG"/.opencode/tmp/*.env; do
  [ -f "$f" ] || continue
  set -a
  . "$f"
  set +a
done
```

`gh.env` keeps working because it matches `*.env`. `GH_TOKEN`,
`GH_CONFIG_DIR` behavior is preserved verbatim. New: `FJ_TOKEN` (and any
`fj-*.env` variables, see 2.4) reach every consumer in the session.

### 2.3 Git credential helper (new toolkit script)

`fj-git-credential` (bash, shipped in the toolkit, installed to
`<org-root>/.opencode/scripts/fj-git-credential` by scaffold):

- Reads the git credential protocol on stdin (`protocol=`, `host=`, `path=`).
- Extracts `path=`; if `fj-<first-path-segment>.env` exists and defines
  `FJ_TOKEN`, emit `username=$FJ_USER` (default `fj.env`'s `FJ_USER` or
  `FJ_USERNAME`) and `password=$FJ_TOKEN`; else fall back to `fj.env`.
- Prints only the two keys. No other output, ever.
- Exits non-zero (no output) if no env file exists or no token is set.

Username default: the `username=` line is sourced, defaulting to `fj` if
absent (Gitea accepts any username with a valid token — but we print one
explicitly so behavior is independent of the server's leniency).

Wiring (documented; scaffold prints it, does NOT edit global gitconfig
silently):

```
git config --global credential.https://<forgejo-host>.helper \
  '!<org-root>/.opencode/scripts/fj-git-credential'
```

One helper line covers the whole host; path segments select per-remote tokens.
Ordering vs. existing helpers (e.g. GitHub's): the helper is keyed by host
prefix, so it never shadows `gh` for github.com.

### 2.4 Per-remote binding (same host, multiple accounts)

Examples of what this yields, without any URL hacks:

| Remote path | Env file | Account |
|---|---|---|
| `owner/repo` | `fj.env` | default |
| `owner2/repo` | `fj-owner2.env` | `FJ_USER=owner2` |
| `owner3/other` | `fj-owner3.env` | `FJ_USER=owner3` |

A different forgejo host (second instance) uses its own host-scoped helper
line identical to the first; nothing special.

### 2.5 Scaffold integration

- New marker `.oczjflow-forgejo` (or `--forgejo` on `init`), parallel to
  `.oczjflow-github`/`--github`.
- Auto-enable when a forgejo-capable host is detected in the org's clones
  (extends the existing `HOSTS` detection list; Forgejo instances contribute
  `host=gitea|forgejo` hints or an explicit list entry).
- On enable: create `<org-root>/.opencode/tmp/` mode 700 (exists today) and
  `scripts/`; write the generalized `session-env.sh` block; print (never
  write) the token-creation commands; print the `git config` wiring line.
- Scaffold reports "forgejo session env: present/missing" like the github
  line today.

### 2.6 Sandbox side

- Helper ships in the image alongside `gh`.
- Wiring is done at run time, not image time: operator/create surfaces
  `FJ_TOKEN` via a provider (same pattern as hosted inference); the base
  egress policy is unchanged; the internal HTTP service path
  (`forgejo-http.<ns>.svc.cluster.local:<port>`) is the only sanctioned
  reachability today for private-split-horizon instances (named hosts fail
  policy-DNS staging pin validation — recorded in the prior incident note).
- Anonymous reads (API/LS-remote) are allowed without any token; the helper
  simply fails closed when `fj.env`/`FJ_TOKEN` is absent.

### 2.7 Multi-remote worked example

A clone carrying (placeholders only):

```
origin          https://github.com/<upstream-org>/<repo>   (GitHub, anonymous read / gh)
upstream-fork   https://github.com/<my-org>/<repo>         (GitHub, gh, same GH_TOKEN)
origin-mirror   https://<forgejo-host>/<mirror-org>/<repo> (self-hosted, read-only mirror)
own-fork        https://<forgejo-host>/<my-user>/<repo>    (self-hosted, push with fj-<my-user>.env)
localprivate    /path/to/bare.git                          (file, no auth)
```

`git fetch origin` → gh helper → `GH_TOKEN`. `git fetch origin-mirror` →
`fj-git-credential` → `fj.env` (or fails closed). `git push own-fork` → same
helper, path wins → `fj-<my-user>.env` → `FJ_USER=<my-user>` + `FJ_TOKEN`.

## 3. Token lifecycle

- Create: user runs the printed `umask 077; printf … > fj.env` once per file.
- Rotate: overwrite the `*.env` file; open shells re-source on next tab spawn
  (no daemon); long-lived shells pick it up on next source.
- Leak response: revoke token at the issuing server; recreate the env file.
  Helper output contains the token only on the credential channel; it is
  never logged (git redacts helper output on error paths; fixture scans
  guard against regressions).

## 4. Back-compat and failure modes

- GitHub-only org: zero diff in behavior (no `.oczjflow-forgejo`, no
  `fj.env`; the `*.env` loop sources `gh.env` identically to before).
- Missing/empty `fj.env` with forgejo remote: helper exits non-zero, git
  falls back to prompting (interactive) or fails (non-interactive). No silent
  anonymous fallback for pushes.
- Malformed env file: `set -a; . file` is inside the session script — a
  syntax error aborts sourcing loudly at tab start (existing behavior for
  `gh.env`, unchanged).
- Helper version skew (self-hosted older than 1.21 username rules): the
  `FJ_USER` default (`fj`) works against all Gitea versions; explicit
  `FJ_USER` per env file overrides.
- Token echoed by a buggy helper: fixture scans assert helper stdout matches
  exactly `username=…\npassword=…\n`.

## 5. Verification plan

Fixture-driven (BATS or shunit, matching repo CI):

- scaffold with no marker → no forgejo artifacts written; `session-env.sh`
  contains the `*.env` loop and remains valid bash.
- scaffold with `--forgejo` → scripts/ + tmp/ created mode 600/700; token
  file absent; print output contains the creation command and host wiring
  line; nothing secret in output.
- helper: host-only selection; path selection; missing files; extra keys in
  env files ignored; token not on stderr; stdout byte-exact.
- session sources multiple `*.env` files; `GH_TOKEN`/`FJ_TOKEN` both visible;
  ordering is glob order (documented, not relied upon).
- end-to-end (optional, network-tagged): `git ls-remote` via a stub HTTP
  server asserting the `Authorization` header carried the right token for the
  right path — no real hostnames.
- existing render/init/status suite: unchanged green.

## 6. Rollout

Single PR series: (1) helper + fixtures, (2) scaffold/session changes,
(3) docs. Toolkit snapshot rebuild in the image repo is a follow-up change,
tracked in `tasks.md` (T008/T009), not part of the normative increment.
