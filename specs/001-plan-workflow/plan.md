# Implementation Plan: Pre-Spec Plan Workflow

**Branch**: `feat/plan-workflow` | **Date**: 2026-11-24 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-plan-workflow/spec.md`

## Summary

Add an org-wide, local-only plan staging area at `<org-root>/.opencode/plans/`
and `oczjflow plan` subcommands that allocate ids, validate briefs, resolve the
correct SpecKit root, print the promotion sequence, and record the resulting
spec directory. Promotion deliberately leaves spec generation to SpecKit and
omits `--number` so feature numbers stay globally unique.

## Technical Context

**Language/Version**: Bash 5.x; no new runtime language.

**Primary Dependencies**: git, coreutils, awk/sed, jq (already required by
`worktrees`), zellij (status only), and SpecKit's own `.specify/scripts` for
spec creation. No new packages.

**Storage**: Local plan files under `<org-root>/.opencode/plans/` (never
committed). Committed specs live under the SpecKit root's `specs/`.

**Testing**: `tests/render.sh`, isolated fixtures via `OCZJFLOW_SRC_ROOT`; no
zellij session and no network required.

**Target Platform**: Linux (Fedora), bash.

**Project Type**: Single-project CLI (`bin/oczjflow`) with templates and tests.

**Performance Goals**: Plan operations are linear in the number of plan files;
no background services or network calls.

**Constraints**: Additive to the existing plain/repo layouts; preserve existing
token and AGENTS.md ownership contracts; never print or write secrets.

**Scale/Scope**: Dozens of plans per org; one primary target per plan.

## Constitution Check

| Principle | Check | Notes |
| --- | --- | --- |
| I. Bash-only, dependency-light | PASS | All logic stays in `bin/oczjflow`; `awk` handles front matter |
| II. Additive compatibility | PASS | New `plan` subcommand; existing commands and plain rendering unchanged |
| III. Local artifacts, committed contracts | PASS | Plans are local; specs are committed and self-contained |
| IV. Verify with fixtures | PASS | `l1`–`l11` cover both layouts; full suite is 61 assertions |
| V. Token and secret isolation | PASS | No token paths touched; plan output contains no secrets |

No violations; no complexity tracking required.

## Project Structure

### Documentation (this feature)

```text
specs/001-plan-workflow/
├── spec.md
├── plan.md
└── tasks.md
```

### Source Code (repository root)

```text
bin/oczjflow                 # plan new/list/ready/promote/link, status counts
templates/plan.md.tmpl       # plan brief template
templates/AGENTS.md.tmpl     # "Plans and SpecKit" section
tests/render.sh              # l1-l11 plan assertions
README.md                    # plan workflow documentation
.specify/                    # SpecKit installation (templates, scripts, constitution)
AGENTS.md                    # repo-level SPECKIT context block
```

## Design Decisions

- **Id allocation**: scan `plan-[0-9][0-9][0-9][0-9]-*.md`, take the maximum,
  create under `set -o noclobber`, retry on collision, bounded at 100 attempts.
- **Front matter**: flat `key: value`; parsed and rewritten with `awk` so there
  is no YAML dependency and formatting stays stable.
- **Target validation**: `organization` requires the org root to be a git
  repository; otherwise the target must exist below the org root and contain
  `.git` (clone or submodule).
- **SpecKit root resolution**: repository layout with `.specify` at the org root
  uses the org root; otherwise the target repository. This matches the observed
  ExampleOrg layout, where submodules have no `.specify`.
- **Promotion is not spec generation**: `plan promote` prints the sequence and
  records `speckit_root`; it never writes `spec.md` or runs `/speckit.*`.
- **Numbering**: the printed instruction explicitly says not to pass
  `--number`, so `create-new-feature.sh` allocates from the global maximum.
- **Validation**: required sections must contain real text, not only headings or
  the template's single-line HTML comments.
- **Status**: `draft`, `ready`, `promoted`, `superseded`, `abandoned`; terminal
  statuses cannot be marked ready.

## Complexity Tracking

No constitutional or architectural violations.
