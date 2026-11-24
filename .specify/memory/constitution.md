# oczjflow Constitution

## Core Principles

### I. Bash-Only, Dependency-Light

The CLI must remain a bash script that runs with coreutils, git, and the tools it
already integrates with (zellij, jq, opencode). New runtime languages or
libraries require an explicit justification; helper logic belongs in small shell
functions with tests.

### II. Additive Compatibility

Existing organization layouts must keep working. Plain-layout rendering and
behaviour stay byte-compatible unless a change is explicitly opted in. New
features are added as separate branches, subcommands, or mode-specific sections
rather than by rewriting the default path.

### III. Local Artifacts, Committed Contracts

`.opencode/` is a local working area and must never be committed or depended on
by committed artifacts. Durable contracts — `AGENTS.md` regions, SpecKit specs,
README documentation — are committed and self-contained. A committed spec must
not reference a local plan file.

### IV. Verify With Fixtures

Every behaviour change adds or updates assertions in `tests/render.sh`, using
isolated fixtures under `OCZJFLOW_SRC_ROOT`. Tests must not touch a real org,
require a running zellij session, or depend on network access. A change is not
complete until the full suite passes.

### V. Token and Secret Isolation

Never write tokens or credentials into a repository, a generated file, or test
output. Preserve the documented file modes (`600` for token/session files, `700`
for config directories) and keep `GH_TOKEN`/`GH_CONFIG_DIR` workspace-local.
Status output must report presence and validity without printing secrets.

## Additional Constraints

- Apache-2.0 licensing with SPDX headers on source files.
- Conventional commit messages; no secrets in commit content.
- Do not regress the per-session token contract or the `AGENTS.md` ownership
  region.
- Prefer warnings over hard failures for environmental drift; reserve errors for
  conditions the user must fix before proceeding.

## Development Workflow

- Work on a feature branch; keep changes focused.
- Update README and the `AGENTS.md` template when a contract changes.
- Run `bash tests/render.sh` before committing.
- Keep generated plans and specs consistent with the plan workflow: plans are
  local, specs are committed.

## Governance

This constitution governs changes to oczjflow. Amendments require a commit that
updates this file and explains the rationale. When a change conflicts with a
principle, document the conflict and the justification in the commit message and
the relevant spec's Constitution Check section.

**Version**: 1.0.0 | **Ratified**: 2026-11-24 | **Last Amended**: 2026-11-24
