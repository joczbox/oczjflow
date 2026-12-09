# Feature Specification: Worktree-Scoped Sessions

**Feature Branch**: `002-worktree-scoped-sessions`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Worktree-scoped sessions: make each git worktree for a repository a first-class work scope so development tasks and pull request reviews run in parallel without branch collisions, shared working directories, or loss of organization configuration."

## Clarifications

### Session 2026-12-08

- Q: When a development scope uses a newly created `dev/<slug>` branch that has no upstream, which remote should an explicit push target by default? → A: `origin`.
- Q: Should opening a scope launch the editor client inside its terminal tab? → A: No. The terminal tab is a shell for commands and logs; editor sessions live in the user's editor client and are bound to the scope directory and session ID.
- Q: Should every review use a local `review/pr-<n>` staging branch? → A: No. Reviews have two modes: `observe` (local staging, push only with an explicit target) and `author` (the pull-request head branch, adopting an existing checkout, normal push). The default is `author` when the current user is the pull-request author and `observe` otherwise.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Develop and review in parallel (Priority: P1)

A developer keeps a feature branch checked out in one work scope and a pull
request checked out in another. Each scope has its own directory, branch and
terminal tab, plus an editor session bound to that directory. Switching between
them is a single navigation action, and neither scope can see or disturb the
other's uncommitted work.

**Why this priority**: This is the core need. Without it, review and development
must take turns in one checkout, or the reviewer must use indirect commands
against a directory the editor session does not own.

**Independent Test**: For one repository, create a development scope on a
feature branch and a review scope on a pull request. Verify that both exist at
distinct paths with distinct branches and bound editor sessions, make a change in
each, and confirm the changes never appear in the other scope.

**Acceptance Scenarios**:

1. **Given** a repository with a development scope, **When** a review scope is
   created for a pull request, **Then** both scopes exist at distinct paths with
   distinct branches and distinct bound editor sessions.
2. **Given** two active scopes for the same repository, **When** the user
   switches between them, **Then** each shows its own branch and uncommitted
   changes, and neither shows the other's.
3. **Given** two pull requests whose head branches share a name, **When** both
   review scopes are created, **Then** both succeed because their local review
   branches are unique.
4. **Given** a branch already checked out in one scope, **When** another scope
   requests the same branch, **Then** creation fails and names the existing
   checkout.

---

### User Story 2 - Keep organization rules in every scope (Priority: P1)

A new scope behaves like working in the organization: the organization's
instructions, agents, commands, skills, plugins, and external tool connections
are available, and content from an untrusted pull request cannot replace them.

**Why this priority**: A scope that silently loses the review tooling or the
organization rules is worse than no scope, because it looks correct while
reviewing without the expected safeguards.

**Independent Test**: Open a new scope, confirm that named organization guidance
and the configured review tooling are available, then add configuration and
environment files to the checkout and confirm they change nothing in the
session.

**Acceptance Scenarios**:

1. **Given** a new scope, **When** its editor session starts, **Then** the
   organization's instructions and configured agents, commands, and skills are
   available.
2. **Given** a scope created from untrusted pull-request content, **When** that
   content adds configuration, plugin, or environment files, **Then** they are
   not executed and do not change the inherited organization configuration.
3. **Given** an organization configuration change, **When** the scope is
   refreshed or reopened, **Then** the change applies without editing the
   checkout.

---

### User Story 3 - Manage parallel scopes over time (Priority: P2)

A developer can list active scopes, see drift between the checkout, terminal
tab and editor session, and close finished scopes without leaving stale
directories or sessions behind.

**Why this priority**: Parallel work accumulates quickly; without lifecycle
handling the workspace becomes harder to trust than the single-checkout model.

**Independent Test**: Create several scopes, remove one worktree outside the
tooling, run status, and close the remaining scopes in both clean and dirty
states.

**Acceptance Scenarios**:

1. **Given** several scopes, **When** they are listed, **Then** each shows its
   repository, branch or detached state, role, path, and whether its terminal
   tab and editor session are active.
2. **Given** a worktree removed outside the tooling, **When** status runs,
   **Then** it reports the missing worktree and the stale tab or session.
3. **Given** a clean scope, **When** it is closed, **Then** its terminal tab and
   metadata are removed and its editor session is kept or deleted according to
   the request.
4. **Given** a dirty scope, **When** it is closed without force, **Then** it
   refuses and lists the dirty files.

---

### User Story 4 - Classify branches and push safely (Priority: P2)

A developer can tell specification work, development work, and review work
apart by branch name, and a push goes to the intended destination rather than a
local staging branch.

**Why this priority**: Parallel scopes increase the chance of pushing a review
branch or colliding with an upstream branch name.

**Independent Test**: Create a scope for an existing upstream branch, one for a
new issue, and one for a pull request; verify the branch names, tracking, and
push behaviour.

**Acceptance Scenarios**:

1. **Given** an upstream branch exists, **When** a development scope is created
   for it, **Then** the branch is adopted with tracking and not renamed.
2. **Given** no upstream counterpart, **When** a development scope is created
   for an issue, **Then** a `dev/issue-<n>` branch is created.
3. **Given** specification-backed work, **When** it is promoted, **Then** the
   branch keeps the `NNN-slug` form and the specification directory matches it.
4. **Given** a review scope with a commit, **When** a push is requested without
   an explicit pull-request target, **Then** the push is refused; with the
   target, it updates the pull-request head branch and never `review/pr-<n>`.
5. **Given** a development scope on a newly created `dev/<slug>` branch with no
   upstream, **When** an explicit push runs without a named remote, **Then** it
   targets `origin`.

### Edge Cases

- A branch is already checked out in another worktree: creation must fail with
  the existing location rather than moving or detaching it silently.
- The target path exists but is not a registered worktree: creation must refuse
  instead of writing into an unrelated directory.
- A pull request cannot be fetched, is closed, or was force-pushed: the review
  scope must report the failure and must not reset a dirty checkout.
- A worktree is removed outside the tooling while its tab or session is open:
  status must report the drift and closing must handle the missing directory.
- Two scopes derive the same identity: creation must refuse the collision.
- The canonical checkout is dirty or is on the branch being requested: creation
  must explain the conflict and leave the canonical checkout untouched.
- Organization configuration or instructions are missing or invalid: the scope
  must report the missing source rather than starting with partial rules.
- Pull-request content adds configuration, plugin, or environment files: none
  may be executed or allowed to replace the organization overlay.
- A scope name is longer than the terminal tab can display: the identity
  must remain stable and only the display name may be shortened.
- An editor session is deleted or moved while its scope exists: status must
  report the mismatch and reopening must create or resume a valid session.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A work scope MUST be identified by organization, repository, and a
  scope slug. Its directory, terminal tab, and optional editor session title MUST be
  derived deterministically from those values, and the slug MUST be independent
  of the branch name.
- **FR-002**: Scope discovery MUST use the repository's worktree records as the
  source of truth and MUST distinguish the canonical checkout, branches,
  detached states, and locked or prunable worktrees.
- **FR-003**: Scope creation MUST support adopting an existing branch, creating a
  branch from a base revision, and checking out a revision detached. It MUST
  refuse a branch already checked out elsewhere and MUST refuse a path that
  exists but is not a registered worktree.
- **FR-004**: Review creation MUST support two first-class modes. `observe`
  creates a unique local `review/pr-<n>` staging branch and refuses a push
  unless explicitly targeted at the pull request. `author` checks out the
  pull-request head branch, adopting an existing checkout when present, and
  permits normal pushes to it. The mode MUST default to `author` when the
  current user is the pull-request author and `observe` otherwise, with an
  explicit override. Both modes MUST record the head remote and branch and MUST
  refresh without discarding uncommitted work.
- **FR-005**: The terminal tab set MUST be reconcilable with the scope set:
  create a tab per active scope with the scope directory, identify tabs by
  directory, keep display names derived from the scope, and prune tabs for
  scopes that no longer exist.
- **FR-006**: Each scope MUST have an environment generated outside the checkout
  and loaded after the organization environment. It MUST support a per-scope
  cluster profile override and MUST NOT execute environment files from the
  checkout.
- **FR-007**: Each scope MUST inherit the organization's instructions, agents,
  commands, skills, plugins, and external tool connections through a generated
  overlay outside the checkout. Checked-out content MUST NOT be able to replace
  or extend that overlay.
- **FR-008**: Each scope MAY have one editor session rooted at the scope
  directory, managed by the user's editor client. Opening a scope MUST prepare
  its terminal tab as a shell and MUST NOT launch or create an editor client.
  Listing MUST show the scope, directory, bound session, and busy or idle
  state.
- **FR-009**: Closing a scope MUST remove its terminal tab and metadata, MUST
  remove the worktree only when clean or explicitly forced, and MUST keep the
  editor session unless deletion is explicitly requested.
- **FR-010**: Status MUST report drift between worktrees, tabs, editor sessions,
  overlays, and environments for an organization.
- **FR-011**: Privacy scanning MUST accept a worktree whose common repository
  directory belongs to an organization repository.
- **FR-012**: Plan promotion MUST be able to create or target a scope, record it
  in plan metadata, and verify the specification's branch in that scope.
- **FR-013**: The existing canonical-checkout workflow MUST remain unchanged when
  no scope is used.
- **FR-014**: Branch creation MUST adopt an existing upstream branch with
  tracking. When no upstream counterpart exists it MUST create `dev/<slug>`
  (including `dev/issue-<n>`); an explicit name MUST be honoured, and
  specification-backed work MUST keep the `NNN-slug` form.
- **FR-015**: An `observe` review scope MUST default to a restricted permission
  posture that prevents pushing to the pull-request branch without an explicit
  target. An `author` review scope MUST allow normal pushes to the
  pull-request head branch and MUST NOT require `--to-pr`.
- **FR-016**: A scope MUST NOT expose another scope's working tree or uncommitted
  changes, and concurrent scopes for one repository MUST NOT require a shared
  working directory.
- **FR-017**: An explicit push of a newly created development branch with no
  upstream MUST target the repository's `origin` remote unless a different
  remote is specified.

### Key Entities

- **Work scope**: One worktree-backed working copy for an organization
  repository, with a slug, path, branch or detached revision, role, and optional
  pull-request or issue reference.
- **Scope registry entry**: Metadata outside the checkout recording the role,
  branch, pull-request or issue number, base revision, push target, editor
  session, and creation time. Git remains the source of truth for existence.
- **Scope environment**: Values generated outside the checkout and loaded after
  the organization environment, including an optional cluster profile.
- **Scope overlay**: The generated instructions, agents, commands, skills,
  plugins, and external tool connections inherited by every scope.
- **Branch class**: Specification-backed (`NNN-slug`), development
  (`dev/<slug>` or an upstream name), or review (`review/pr-<n>`), with its
  push destination.
- **Editor session**: One conversation and tool context rooted at a scope
  directory, with a stable identity, scope, and busy or idle state.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A developer can run two development scopes and two review scopes
  for one repository at the same time, each on a different branch, with zero
  branch-collision failures.
- **SC-002**: A new scope makes the organization's instructions and the named
  review tooling available without copying files into the checkout.
- **SC-003**: No scope loads environment or configuration from checked-out
  content; adding such files to a review checkout changes nothing in the
  session.
- **SC-004**: Status detects all four drift conditions — a missing tab, a removed
  worktree, a stale overlay, and a missing environment — in one run.
- **SC-005**: Closing a clean scope removes its tab and metadata; closing a dirty
  scope refuses without force; both report the outcome.
- **SC-006**: Adopting an existing upstream branch requires zero renames, and
  creating a branch without an upstream uses the development convention.
- **SC-007**: The existing single-branch workflow and its full regression suite
  pass unchanged.
- **SC-008**: Switching between two active scopes takes a single navigation
  action and does not change either scope's branch.

## Assumptions

- The workflow runs in zellij with one session per organization, and editor
  sessions are opencode sessions.
- Worktrees live outside the organization root under the host-scoped worktree
  root; this feature does not move them.
- Git worktree records are authoritative; the registry never invents a scope.
- A single developer works on one machine; multi-user coordination is out of
  scope.
- Review branches are local; pushing a review fix is explicit and targets the
  pull-request head.
- A newly created development branch with no upstream pushes to `origin` unless
  a different remote is specified.
- Existing branches are adopted, never renamed.
- Network access is available for fetch and push; failures are reported rather
  than retried silently.
- The organization's local configuration and instructions are trusted;
  checked-out pull-request content is not.
- Editor sessions are kept when a scope is closed unless deletion is requested.
- A scope is active when it is explicitly opened or has a recorded editor
  session; listing without that flag includes all scopes.
- Out of scope: containers or virtual machines per scope, multi-user
  coordination, and replacing the editor's own worktree creation.
