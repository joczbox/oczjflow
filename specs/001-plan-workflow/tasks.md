# Tasks: Pre-Spec Plan Workflow

**Input**: Design documents from `/specs/001-plan-workflow/`

**Prerequisites**: plan.md, spec.md

**Tests**: `tests/render.sh` assertions `l1`–`l11` cover the plan lifecycle.

**Organization**: Tasks are grouped by user story so each story remains
independently verifiable.

> **Status**: Captured after implementation (dogfood). Checked tasks reflect the
> delivered work; unchecked tasks are follow-ups.

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Establish the template and the development environment.

- [x] T001 Add the plan brief template at `templates/plan.md.tmpl`
- [x] T002 Create the feature branch `feat/plan-workflow`
- [x] T003 Install SpecKit 0.10.2 with the opencode integration (`.specify/`, repo `AGENTS.md`)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared helpers used by every plan command.

- [x] T004 Add flat front-matter helpers `plan_field` and `plan_set_field` in `bin/oczjflow`
- [x] T005 Add org-global id allocation `plan_next_id` with `noclobber` retry in `bin/oczjflow`
- [x] T006 Add `plan_resolve` and `plan_id_of` for id/file handling in `bin/oczjflow`
- [x] T007 Add `plan_section_has_content` to ignore headings, blanks, and template comments in `bin/oczjflow`

**Checkpoint**: Helpers are available; user-story commands can be implemented.

---

## Phase 3: User Story 1 - Author one plan brief per effort (Priority: P1) 🎯 MVP

**Goal**: Create and inspect one plan brief per effort in the org-wide directory.

**Independent Test**: Create two plans, inspect ids/front matter, and revise the
first in place.

### Implementation for User Story 1

- [x] T008 [US1] Implement `plan new` with slug/target validation and template render in `bin/oczjflow`
- [x] T009 [US1] Implement `plan list` with status filtering and table output in `bin/oczjflow`
- [x] T010 [US1] Document the one-file-per-effort and revision-history rules in `templates/AGENTS.md.tmpl` and `README.md`

---

## Phase 4: User Story 2 - Promote a ready plan into SpecKit (Priority: P1)

**Goal**: Validate a ready brief and hand it to SpecKit at the correct root.

**Independent Test**: Promote a ready plan, create a spec directory, link it, and
verify the plan moves to `promoted`.

### Implementation for User Story 2

- [x] T011 [US2] Implement `plan ready` section validation and status update in `bin/oczjflow`
- [x] T012 [US2] Implement `plan promote` root resolution, `.specify` check, and printed sequence in `bin/oczjflow`
- [x] T013 [US2] Implement `plan link` spec verification and status/spec update in `bin/oczjflow`
- [x] T014 [US2] Prefer the org root in repository layout when it has `.specify`
- [x] T015 [US2] Resolve the target repository in plain layout

---

## Phase 5: User Story 3 - Review plan state (Priority: P2)

**Goal**: Make plan state visible without duplicating SpecKit's tracker.

**Independent Test**: Create one draft and one promoted plan; verify list and
counts.

### Implementation for User Story 3

- [x] T016 [US3] Report plan counts by status in `cmd_status` in `bin/oczjflow`
- [x] T017 [US3] Support `plan list --status`

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Documentation, tests, and real-world dogfooding.

- [x] T018 [P] Add assertions `l1`–`l11` to `tests/render.sh`
- [x] T019 [P] Document the plan workflow in `README.md`
- [x] T020 [P] Add the "Plans and SpecKit" section to `templates/AGENTS.md.tmpl`
- [x] T021 Refresh the org `AGENTS.md` with `oczjflow init gogs/roddiekieley`
- [x] T022 Create the dogfood brief `.opencode/plans/plan-0001-plan-workflow.md`
- [x] T023 [P] Create `specs/001-plan-workflow/spec.md` through SpecKit's feature creation
- [x] T024 [P] Create `specs/001-plan-workflow/plan.md`
- [x] T025 [P] Create `specs/001-plan-workflow/tasks.md`
- [x] T026 Record the spec with `oczjflow plan link gogs/roddiekieley 0001 specs/001-plan-workflow`
- [x] T027 Merge `feat/submodule-org-root` into `main`
- [x] T028 Merge `feat/plan-workflow` into `main`
- [ ] T029 Push `main` (blocked: the github.com token lacks contents:write)

## Dependencies & Execution Order

- Phase 1 → Phase 2 → US1 → US2 → US3.
- Tests (`T018`) accompany the implementation; they are not a separate gate in
  this retrospective capture.
- T021–T026 depend on the tooling in Phases 2–5.
- T027–T029 are release follow-ups.

## Notes

- Plans are local-only; none of these tasks stages `.opencode/plans`.
- Spec generation is owned by SpecKit; `plan promote` only prints the sequence
  and records the root.
- The `--number` omission is part of the contract and is asserted by `l6`.
