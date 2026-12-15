# Proposal: Forgejo token contract for oczjflow

Status: proposed (not implemented)
Date: 2026-12-15

## Summary

Extend oczjflow's per-org session-token contract — today GitHub-only and
host-scoped — to self-hosted Gitea/Forgejo instances, and generalize it so a
repository carrying multiple remotes can bind a different token per remote.

The change adds: a generic `$ORG/.opencode/tmp/*.env` loop to the generated
`session-env.sh`, an `fj.env` token file convention, an `fj-git-credential`
git helper shipped in the toolkit, a `.oczjflow-forgejo` opt-in marker
(mirroring `.oczjflow-github`), per-path token selection inside the helper for
same-host multi-account remotes, and documented OpenShell provider injection
for sandboxes.

## Why

Real working sessions now push to a self-hosted Forgejo as well as to GitHub.
Today the GitHub path is supported by a two-part contract: `gh.env` in the
session tmp dir (sourcing `GH_TOKEN`) plus a host-scoped git credential
helper (`gh auth git-credential`). Git operations against GitHub authenticate
with no token in any remote URL or committed file. The Forgejo path has none
of this: tokens are exported by hand into a live shell, no credential helper
is wired, and remote URLs are the only place friction shows up.

Concretely, the working tree for one repo commonly carries: an upstream
GitHub remote, a GitHub fork of it, a local bare mirror (no auth), and a
Forgejo mirror or fork. Each of those remotes deserves exactly the same
first-class treatment the GitHub remote already has — and the two GitHub
remotes today already share `GH_TOKEN`, which is correct for one account and
insufficient for more than one.

## What Changes

## What Changes

Federate the per-org session token contract to self-hosted Gitea/Forgejo:

- session-env sources every `tmp/*.env` (gh.env unchanged);
- new `fj-git-credential` helper selects per-path tokens
  (`fj-<owner>.env` over `fj.env`), host-scoped wiring, byte-exact output;
- `init`/`scaffold` enable via `.oczjflow-forgejo` marker, `--forgejo`, or
  Gitea/Forgejo remote detection; scaffold installs the helper and prints
  (never writes) token creation + wiring commands;
- sandbox injection documented as provider-only; base egress policy unchanged;
  forgejo-only scope, GitHub untouched.

## Current state (as-is)

1. **Session env contract (host)**: oczjflow's `init`/`scaffold` render
   `<org-root>/.opencode/session-env.sh`. If the GitHub contract is enabled
   (org rooted on `github.com`, or `.oczjflow-github` marker, or `--github`),
   it creates `ghconfig/` + `tmp/` and appends a block exporting
   `GH_CONFIG_DIR=$ORG/.opencode/ghconfig` and sourcing `tmp/gh.env`
   (mode 600, user-created) which exports `GH_TOKEN`. `gh` then works for any
   consumer in that session.
2. **Git auth (host)**: a host-scoped credential helper
   (`credential.https://github.com.helper=!gh auth git-credential`) completes
   the contract: `git` asks `gh`, `gh` reads `GH_TOKEN`. No tokens in remote
   URLs, `.gitconfig`, or the tree.
3. **Sandbox auth**: real tokens never bake into the image; providers inject
   them into the sandbox environment at run time (hosted-inference path is the
   shipped example). The base egress policy is unchanged.
4. **Forgejo today**: a manually exported `FJ_TOKEN`, no credential helper,
   no env file, no marker, no provider path documented. Anonymous reads work;
   pushes require ad hoc handling.
5. **Multi-remote**: a clone with multiple remotes on multiple hosts must
   authenticate per remote today by swapping environment by hand; there is no
   per-remote binding and no same-host multi-account story.

## Increment requirements (to-be)

- **R1** Session env generalized: the generated `session-env.sh` sources every
  `$ORG/.opencode/tmp/*.env` (mode 600) with `set -a`; `gh.env` keeps working
  unchanged.
- **R2** A toolkit-shipped `fj-git-credential` helper prints
  `username=…` / `password=…` from stdin-selected env files; usable as a
  host-scoped git credential helper, exactly parallel to `gh`.
- **R3** Scaffold/init wiring: forgejo contract enabled by
  `.oczjflow-forgejo` marker / `--forgejo` flag / forgejo host detection in
  clones; scaffold never writes a token, only prints the creation command.
- **R4** Per-remote selection inside the helper: stdin `path=` selects an
  optional per-path `fj-<name>.env` (e.g. per fork) before falling back to
  `fj.env`; enables multiple accounts on one host with one helper line.
- **R5** Same-host multi-account documented and tested; separate usernames
  supported (`username=` printed from the selected env file, not hard-coded).
- **R6** Sandbox parity: helper present in the image; provider injection
  (`FJ_TOKEN`) documented as the only sanctioned path for writable sandbox
  forgejo access; anonymous reads remain allowed without any token.
- **R7** Strict additivity: no behavior change for GitHub-only orgs; no
  change to `gh.env`/`ghconfig` semantics; global gitconfig is not rewritten
  blindly (wiring is additive and reported, never silently clobbered).
- **R8** No-secrets-in-artifacts invariant enforced by fixtures and fixtures
  scans: no real hostnames, paths, or credentials in specs, fixtures, or the
  rendered AGENTS.md; no token in any git remote URL.
- **R9** Documentation: session contract doc, token creation/rotation,
  multi-remote binding, provider injection, migration note from manual
  `FJ_TOKEN` exports.

## Non-goals

- Minting or rotating tokens programmatically (expiry/rotation UX).
- A `fj` CLI clone of `gh` (API client, `pr` commands, etc.).
- Web UI / login flows for Forgejo.
- Changing GitHub-contract semantics, or the base egress policy.
- Global multi-account management beyond the git helper (no credential store).

## Data Classification

| Item | Class | Handling |
|---|---|---|
| `gh.env`, `fj.env`, `fj-<name>.env` | RESTRICTED | mode 600, `.opencode/tmp/` (git-ignored), never logged, printed, or committed |
| Git helper stdout | RESTRICTED | token emitted as `password=` only; never echoed to logs/args |
| Scratch fixtures/tests | PUBLIC | synthetic hosts (`forgejo.example.com`) and synthetic tokens only |
| Spec/design/docs in this change | PUBLIC | placeholder hosts/paths only |
| Provider definitions/values | RESTRICTED | created site-side; never in this change |

## Constitution Alignment

- **I. Bash-Only, Dependency-Light** — PASS: helper and scaffold are bash;
  no new dependencies (git, sed, coreutils only).
- **II. Additive Compatibility** — PASS: opt-in marker/flag and additive
  `*.env` sourcing; GitHub-only orgs see zero behavior change.
- **III. Local Artifacts, Committed Contracts** — PASS: spec and fixtures
  are committed; tokens/env files are local artifacts, never committed.
- **IV. Verify With Fixtures** — PASS: BATS/shunit fixtures with synthetic
  hosts/tokens; existing render/init/status suite stays green.
- **V. Token and Secret Isolation** — PASS: no secret in remote URLs,
  fixtures, logs, specs, or status output; helper emits token only on the
  credential protocol channel.
