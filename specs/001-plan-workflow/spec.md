# Feature Specification: Pre-Spec Plan Workflow

**Feature Branch**: `feat/plan-workflow` (feature directory `001-plan-workflow`)

**Created**: 2026-11-24

**Status**: Implemented

**Input**: User description: "Pre-spec plan workflow: org-wide plan briefs in `.opencode/plans` with deterministic promotion into SpecKit specifications."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Author one plan brief per effort (Priority: P1)

An agent or developer working in the organization tab creates exactly one plan
brief for an effort in the org-wide plans directory, so ideation does not
scatter across repositories or accumulate variant files.

**Why this priority**: Without a single location and one-file-per-effort rule,
the later promotion step has no stable input. This is the foundation of the
workflow.

**Independent Test**: From a clean org, create two plans and verify the files,
ids, and front matter; then verify that revising the first plan edits the same
file.

**Acceptance Scenarios**:

1. **Given** an org workspace with no plans directory, **When** the user runs
   `oczjflow plan new <org> --target <repo> --slug <slug>`, **Then** the command
   creates `<org>/.opencode/plans/plan-0001-<slug>.md` from the template.
2. **Given** an existing plan, **When** another plan is created, **Then** it
   receives the next org-global four-digit id and the `plan-` prefix.
3. **Given** a plan that needs revision, **When** the user edits it, **Then** the
   same file changes and `## Revision history` records the revision; no
   `-revised`, `-CORRECTED`, or `-progress` sibling is created.

---

### User Story 2 - Promote a ready plan into SpecKit (Priority: P1)

A developer turns a ready plan into a SpecKit specification in the correct
repository, without re-typing requirements and without creating duplicate
feature numbers.

**Why this priority**: Promotion is the durability boundary; without it the plan
workflow is only note-taking.

**Independent Test**: With a ready plan and a SpecKit root, run `plan promote`,
then create a spec directory and run `plan link`; verify the plan records the
spec and becomes `promoted`.

**Acceptance Scenarios**:

1. **Given** a plan whose status is not `ready`, **When** promotion is attempted,
   **Then** it fails and names `plan ready` as the required step.
2. **Given** a ready plan, **When** `oczjflow plan promote <org> <id>` runs,
   **Then** it prints the `/speckit.specify` → `/speckit.plan` → `/speckit.tasks`
   sequence and records the resolved `speckit_root`.
3. **Given** a repository-layout org whose root has `.specify`, **When** the plan
   targets a submodule, **Then** promotion targets the org root.
4. **Given** a plain-layout org, **When** the plan targets a repository, **Then**
   promotion targets that repository.
5. **Given** a SpecKit root without `.specify`, **When** promotion is attempted,
   **Then** it fails with an actionable message and does not claim success.
6. **Given** a completed spec directory, **When** `oczjflow plan link` runs,
   **Then** the plan records the spec path, sets `status: promoted`, and warns if
   `specs/<dir>/plan.md` is still missing.

---

### User Story 3 - Review plan state (Priority: P2)

A developer can see which plans are drafts, ready, or promoted, and can spot
promoted plans whose spec directory has disappeared.

**Why this priority**: Observability keeps the local staging area trustworthy
without turning it into a second spec tracker.

**Independent Test**: Create one draft and one promoted plan, run `plan list` and
`status`, and verify the ids, statuses, targets, and counts.

**Acceptance Scenarios**:

1. **Given** several plans, **When** `oczjflow plan list <org>` runs, **Then** it
   shows id, status, target, spec, and slug, and supports `--status`.
2. **Given** plans in several states, **When** `oczjflow status <org>` runs,
   **Then** it reports counts by status.

### Edge Cases

- A plan targets `organization` while the org root is not a git repository:
  promotion must fail, because SpecKit requires a repository.
- Two agents allocate an id at the same time: allocation must not overwrite an
  existing file; the losing writer retries with the next id.
- A promoted plan is edited: the spec remains the source of truth; the plan
  records the revision but does not silently rewrite the committed spec.
- A spec directory recorded in `spec:` is removed: `plan list` shows the recorded
  path, and `status`/review can reveal the missing directory.
- A plan targets a path containing `/` in a repository layout: the path is
  accepted; the plan remains at the org root.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Plans MUST live only in `<org-root>/.opencode/plans/` and MUST be
  named `plan-NNNN-slug.md`, where `NNNN` is an org-global zero-padded sequence.
- **FR-002**: A plan MUST carry front matter with `plan`, `slug`, `status`,
  `created`, `updated`, `target`, `speckit_root`, `spec`, `supersedes`, and
  `related`.
- **FR-003**: `status` MUST be one of `draft`, `ready`, `promoted`, `superseded`,
  or `abandoned`.
- **FR-004**: `oczjflow plan new` MUST validate the slug and target, allocate the
  next id without clobbering an existing file, render the template, and print the
  path.
- **FR-005**: `oczjflow plan list` MUST read front matter without a YAML
  dependency and MUST support filtering by status.
- **FR-006**: `oczjflow plan ready` MUST refuse terminal statuses and MUST require
  content in `## Objective`, `## Spec Input`, `## Technical Notes`, and at least
  one of the scenario or requirement subsections before setting `ready`.
- **FR-007**: `oczjflow plan promote` MUST require `ready`, resolve the SpecKit
  root, require `.specify`, record `speckit_root`, and print instructions that
  explicitly omit `--number`.
- **FR-008**: `oczjflow plan link` MUST verify that the spec directory contains
  `spec.md`, set `status: promoted`, and record the spec path relative to the
  SpecKit root.
- **FR-009**: `oczjflow status` MUST report plan counts by status.
- **FR-010**: The generated `AGENTS.md` MUST document the directory, naming,
  lifecycle, revision rule, and promotion commands.
- **FR-011**: Plans MUST remain local-only; no command may stage, track, or commit
  them, and no committed spec may depend on a plan file.
- **FR-012**: A plan MAY name one primary `target` plus a `related` list; one
  promotion MUST produce one spec.

### Key Entities

- **Plan brief**: A local Markdown file with front matter, a behaviour section
  (`Spec Input`), and a technical section (`Technical Notes`).
- **Target**: The primary repository path, or `organization` when the org root is
  a repository and the work is org-level.
- **SpecKit root**: The repository containing `.specify/` where the spec branch,
  `specs/`, and SpecKit scripts live.
- **Spec**: The committed directory `specs/NNN-slug/` containing `spec.md`,
  `plan.md`, and `tasks.md`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From a clean org, `new` → edit → `ready` → `promote` → `link`
  completes without renaming or moving any file.
- **SC-002**: Promotion instructions produce a single globally numbered spec;
  the duplicate-`001` failure mode is not reproducible.
- **SC-003**: Plan files never appear in `git status` in a repository-layout org.
- **SC-004**: All existing render/init/status tests pass, and new tests cover
  plain and repository layouts (61 assertions at implementation time).

## Assumptions

- The user has bash, coreutils, git, jq, and zellij available; SpecKit 0.10.x is
  installed where specs are created.
- Plans are ideation artifacts and are intentionally local; committed specs are
  the durable record.
- One plan produces one spec; genuinely cross-repository work is split into
  related plans.
- A repository-layout org runs SpecKit at its root; submodules do not carry
  `.specify`.
