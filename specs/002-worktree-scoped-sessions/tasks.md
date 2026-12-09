# Tasks: Worktree-Scoped Sessions

**Input**: Design documents from `/specs/002-worktree-scoped-sessions/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/cli.md, quickstart.md

**Tests**: Required by the project constitution (Principle IV), not optional.
Every behavior change adds fixture assertions to `tests/render.sh`; worktree
privacy acceptance adds assertions to `tests/privacy.sh`.

**Organization**: Tasks are grouped by user story. All implementation lives in
`bin/oczjflow` unless a task names another file, so `[P]` markers are used only
where file boundaries or independence genuinely allow parallel work.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: `[US1]`…`[US4]` for user-story phases only
- Every task names the file it changes

## Field constraints (canonical: data-model.md)

Each constrained field below is cited by the implementing tasks. Do not restate
these rules in task text; `data-model.md` is authoritative.

| Field | Constraint | Implementing tasks |
|---|---|---|
| `WorkScope.slug` | `^[a-z0-9]+(-[a-z0-9]+)*$`, ≤64, unique per repo | T005, T013, T030 |
| `WorkScope.path` | `<worktree-root>/<repo_slug>-<slug>`; must not collide | T005, T013 |
| `WorkScope.branch` / `WorkScope.detached_head` | Exactly one is set | T004, T013, T014 |
| `WorkScope.role` | `spec` \| `dev` \| `review` | T007, T013, T014 |
| `WorkScope.pr` | Required for review, forbidden otherwise | T014 |
| `WorkScope.issue` | Development scopes only | T030 |
| `ScopeRegistryEntry.path` | Key; mode 600; stale entries ignored | T006 |
| `ScopeEnvironment.path` | Outside the checkout; mode 600 | T008 |
| `ScopeOverlay.config_path` | Worktree root; mode 600 | T009, T020 |
| `BranchClass.kind/name/upstream/push_remote/push_branch` | Naming and push rules | T007, T029, T030 |
| `EditorSession.id/directory/title/state` | Directory equals scope path | T016, T025 |

## Phase 1: Setup

**Purpose**: Command surface and test scaffolding.

- [x] T001 Add the `worktree` command group, subcommand dispatch and usage output to `bin/oczjflow`; `bash -n bin/oczjflow` must pass.
- [x] T002 [P] Add worktree-root resolution with an `OCZJFLOW_WORKTREE_ROOT` override and host/org scoping to `bin/oczjflow` (`ScopeEnvironment.path`).
- [x] T003 [P] Add fixture helpers to `tests/render.sh`: isolated org and git repository, temporary worktree root, and fake `zellij`/`opencode` executables on `PATH`.

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared primitives every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [x] T004 Implement `git worktree list --porcelain` parsing into scope records (canonical, branch, detached, head, locked, prunable) in `bin/oczjflow` (`WorkScope.branch`, `WorkScope.detached_head`, `WorkScope.head`).
- [x] T005 Implement scope identity: `repo_slug`, slug validation, path derivation, `<repo>@<slug>` parsing and collision checks in `bin/oczjflow` (`WorkScope.slug`, `WorkScope.path`).
- [x] T006 Implement the JSON registry read/write with atomic replacement, mode 600, stale-entry detection and adoption in `bin/oczjflow` (`ScopeRegistryEntry.path`).
- [x] T007 Implement branch class detection and resolution — adopt upstream, `dev/<slug>` fallback, explicit name, reserved `NNN-*`/`review/*` — in `bin/oczjflow` (`WorkScope.role`, `BranchClass.kind`, `BranchClass.name`, `BranchClass.upstream`, `BranchClass.push_remote`, `BranchClass.push_branch`).
- [x] T008 Implement scope environment generation outside the checkout (mode 600, role, optional kube profile, digest) in `bin/oczjflow` (`ScopeEnvironment.path`).
- [x] T009 Implement ancestor overlay generation: `<worktree-root>/opencode.json` and `.opencode` links, with digest, in `bin/oczjflow` (`ScopeOverlay.config_path`).
- [x] T010 Implement `worktree env` to regenerate and report environment and overlay paths and digests in `bin/oczjflow`.
- [x] T011 Extend `privacy_resolve_repo` to accept a worktree whose common git directory belongs to an org repository in `bin/oczjflow`.
- [x] T012 Add fixture assertions for discovery, identity, registry, overlay, environment and worktree privacy acceptance to `tests/render.sh` and `tests/privacy.sh`.

**Checkpoint**: Primitives are ready; user stories can proceed.

## Phase 3: User Story 1 - Develop and review in parallel (Priority: P1) 🎯 MVP

**Goal**: Create development and review scopes with distinct directories, branches and editor sessions, and switch between them without interference.

**Independent Test**: Create one development scope and one review scope for a repository; verify distinct paths, branches and sessions, and that changes in one are invisible in the other.

- [x] T013 [US1] Implement `worktree add` (adopt, new branch from base, detached, clean-checkout check, collision refusal) in `bin/oczjflow` (`WorkScope.role`, `WorkScope.path`, `WorkScope.branch`, `WorkScope.detached_head`).
- [x] T014 [US1] Implement `worktree review` (fetch `refs/pull/<n>/head`, create `review/pr-<n>`, record PR head remote/branch, refuse dirty reset) in `bin/oczjflow` (`WorkScope.pr`, `WorkScope.role`, `WorkScope.branch`).
- [x] T015 [US1] Implement tab creation and matching for a scope using `new-tab --name --cwd -- bootstrap` and `list-panes -j` cwd matching in `bin/oczjflow`.
- [x] T016 [US1] Implement editor session creation, ID recording and pinned launch with `opencode <dir> --session <id>` in `bin/oczjflow` (`EditorSession.id`, `EditorSession.directory`, `EditorSession.title`).
- [x] T017 [US1] Implement `worktree open` (ensure tab, refresh stale environment/overlay, start or resume the session) in `bin/oczjflow`.
- [x] T018 [US1] Add assertions to `tests/render.sh` for parallel scopes, distinct paths and branches, branch-collision refusal, two PRs with identical head names, and working-tree isolation.
- [x] T019 [US1] Add assertions to `tests/render.sh` for tab creation/matching and session pinning using the fake `zellij`/`opencode` executables.

**Checkpoint**: US1 is the MVP and must work independently.

## Phase 4: User Story 2 - Keep organization rules in every scope (Priority: P1)

**Goal**: Every scope inherits organization instructions, agents, commands, skills, plugins and MCP configuration, and untrusted checkout content cannot replace it.

**Independent Test**: Open a scope; confirm named organization guidance and review tooling are available; add untrusted config/env files to the checkout and confirm they change nothing.

- [x] T020 [US2] Fill overlay content: absolute organization `AGENTS.md`, conditional canonical repository `AGENTS.md`, organization plugin paths, merged MCP servers and `.opencode` links in `bin/oczjflow` (`ScopeOverlay.instructions`, `ScopeOverlay.plugin`, `ScopeOverlay.mcp`).
- [x] T021 [US2] Implement the untrusted-content check for tracked `opencode.json`, `.opencode/`, `.claude/` and environment files, and the restricted review posture, in `bin/oczjflow`.
- [x] T022 [US2] Implement overlay/environment digest refresh on open and `worktree env`, including source-change detection, in `bin/oczjflow`.
- [x] T023 [US2] Add assertions to `tests/render.sh` for overlay contents, instruction merge, agent/command links, digest refresh, and ignored or refused untrusted files.

**Checkpoint**: US1 and US2 work independently.

## Phase 5: User Story 3 - Manage parallel scopes over time (Priority: P2)

**Goal**: List scopes, detect drift, and close finished scopes without stale directories, tabs or sessions.

**Independent Test**: Create several scopes, remove one worktree externally, run status, then close clean and dirty scopes and verify each outcome.

- [x] T024 [US3] Implement `worktree close` (close tab, remove registry entry, remove worktree when clean or forced, keep or delete the session) in `bin/oczjflow`.
- [x] T025 [US3] Implement `sessions` joining editor sessions to scopes by directory, with busy/idle state and JSON output, in `bin/oczjflow` (`EditorSession.id`, `EditorSession.directory`, `EditorSession.state`).
- [x] T026 [US3] Extend `status` with scopes and drift kinds (missing worktree, tab, session, stale overlay, missing environment) in `bin/oczjflow`.
- [x] T027 [US3] Implement `tabs --worktrees`, `--all` and `--prune` reconciliation in `bin/oczjflow`.
- [x] T028 [US3] Add assertions to `tests/render.sh` for clean/dirty/forced close, session disposition, drift detection, tab pruning and session joining.

**Checkpoint**: All three stories work independently.

## Phase 6: User Story 4 - Classify branches and push safely (Priority: P2)

**Goal**: Spec, development and review branches are distinguishable, and pushes go to the intended destination.

**Independent Test**: Create scopes for an upstream branch, a new issue and a PR; verify names, tracking and push behavior.

- [x] T029 [US4] Implement `worktree push` (development to upstream or `origin`; review requires `--to-pr`; never push `review/pr-<n>`) in `bin/oczjflow` (`BranchClass.push_remote`, `BranchClass.push_branch`).
- [x] T030 [US4] Implement `--issue` metadata and the `dev/issue-<n>` default, plus reserved-name errors, in `bin/oczjflow` (`WorkScope.issue`, `WorkScope.slug`, `BranchClass.kind`).
- [x] T031 [US4] Integrate `plan promote --create-worktree`, the `speckit_worktree` metadata field, and worktree-aware `plan link` in `bin/oczjflow`.
- [x] T032 [US4] Add assertions to `tests/render.sh` for upstream adoption, `dev/issue-<n>` creation, push targets and refusals, and plan create/link.

**Checkpoint**: All four stories work independently.

## Phase 7: Polish & Cross-Cutting Concerns

- [x] T033 [P] Update `templates/AGENTS.md.tmpl` and `README.md` with the scope table, tab naming, environment and overlay rules, review defaults and push rules.
- [x] T034 [P] Review every new error message and exit code against `specs/002-worktree-scoped-sessions/contracts/cli.md` in `bin/oczjflow`; no secret output.
- [x] T035 Run the five `quickstart.md` scenarios end to end and record the results in `specs/002-worktree-scoped-sessions/quickstart.md`.
- [x] T036 Run `bash tests/render.sh`, `bash tests/privacy.sh`, and the staged privacy scan; commit the implementation.

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)**: starts immediately.
- **Foundational (Phase 2)**: depends on Setup; blocks all stories.
- **US1 (Phase 3)**: depends on Foundational.
- **US2 (Phase 4)**: depends on Foundational; uses US1's `worktree open` for validation.
- **US3 (Phase 5)**: depends on US1 (`open`, tab and session records).
- **US4 (Phase 6)**: depends on US1 (`worktree add`) and Foundational branch classes.
- **Polish (Phase 7)**: depends on the stories being complete.

### Within each story

- Implementation before assertions; assertions must fail before the implementation and pass after.
- US1: T013/T014 → T015/T016 → T017 → T018/T019.
- US2: T020 → T021 → T022 → T023.
- US3: T024 → T025/T026/T027 → T028.
- US4: T029/T030 → T031 → T032.

### Parallel opportunities

- T002 (`bin/oczjflow`) and T003 (`tests/render.sh`) are independent.
- T033 (docs) and T034 (code review) touch different files.
- Most implementation tasks share `bin/oczjflow` and must be sequenced; tests share `tests/render.sh` and must be sequenced.

## Parallel Example: Setup

```bash
Task: "Add worktree-root resolution to bin/oczjflow"
Task: "Add fixture helpers to tests/render.sh"
```

## Implementation Strategy

### MVP first (US1 only)

1. Complete Phases 1–2.
2. Complete Phase 3 (US1).
3. Validate the parallel dev/review scenario independently.
4. Stop for review before US2–US4.

### Incremental delivery

1. Foundation → US1 (parallel scopes) → validate.
2. US2 (organization rules) → validate.
3. US3 (lifecycle and drift) → validate.
4. US4 (branch classes and push) → validate.
5. Polish and full regression.

## Notes

- `data-model.md` is authoritative for field constraints; tasks cite it rather than duplicating rules.
- `contracts/cli.md` is authoritative for command forms, JSON shapes and exit codes.
- No task may commit local artifacts (registry, environment, overlay, plans, specs outside the feature directory).
- Every new command must remain additive: no change to the canonical-checkout behavior when no scope is used.
- Clarified 2026-12-08: a scope's zellij tab is a shell surface for commands
  and logs; OpenCode sessions are client-side and bound by directory and ID.
  `worktree open` does not launch an editor client by default.
- Clarified 2026-12-08: reviews have two first-class modes. `observe` is local
  `review/pr-<n>` staging; `author` uses the PR head branch, adopting an
  existing checkout, and pushes normally. The default follows PR ownership.
