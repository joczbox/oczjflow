# Research: Worktree-Scoped Sessions

## Decisions

### D1. Topology: a tab per scope in the existing org session

**Decision**: Keep `host:org` as the only zellij session. Tabs are
`organization`, one per canonical repository, and one per active scope
(`<repo-slug>@<slug>`).

**Rationale**: Quick switching, one attach target, one organization
environment, and no multiplication of zellij servers. A child session
(`host:org:<slug>`) remains an opt-in escape hatch for work that needs its own
lifetime, but is not the default.

**Alternatives considered**: a child session per worktree (strong isolation,
but session explosion, duplicated env scaffolding and cleanup); panes inside the
repository tab (cramped, unnamed, no stable identity).

### D2. Identity: `repo_slug@slug`, independent of the branch

**Decision**: A scope is keyed by organization, repository slug and scope slug.
The directory is `<worktree-root>/<repo_slug>-<slug>`; the tab is
`<repo_slug>@<slug>`; the editor title contains the same identity. The slug is
independent of the branch name and defaults to the branch with `/` replaced by
`-` (`dev/issue-123` → `dev-issue-123`, `review/pr-4242` → `pr-4242`), with
`--slug` overriding.

**Rationale**: Directory names cannot contain `/`, branches must be free to
follow upstream conventions, and a user may want a short display name. This also
matches opencode's own `<repo>-<name>` worktree naming, so TUI-created
worktrees are adopted rather than duplicated.

**Alternatives considered**: slug equals branch (breaks on `dev/...` and
upstream names); hash-based names (stable but unreadable).

### D3. Git is the source of truth; the registry adds only metadata

**Decision**: Discover scopes with `git worktree list --porcelain`. Store role,
PR/issue number, base, push target, session ID and creation time in a JSON
registry outside the checkout, keyed by scope path. Never use the registry to
claim a worktree exists.

**Rationale**: `git worktree add/remove/prune` can be run by the user, by
opencode, or by IDE tooling. A parallel list would drift immediately.

**Alternatives considered**: a hand-maintained list (drifts); parsing
`git worktree list` human output (unstable); using opencode's worktree cache as
truth (cache-only and per project).

### D4. Branch classes and creation precedence

**Decision**: Four classes:

| Class | Name | Created by |
|---|---|---|
| Spec-backed | `NNN-slug` | `plan promote --create-worktree` |
| Development | existing upstream name, else `dev/<slug>` (including `dev/issue-<n>`) | `worktree add` |
| Review (observe) | `review/pr-<n>` | `worktree review --mode observe` (or auto for non-authors) |
| Review (author) | the pull-request head branch | `worktree review --mode author` (adopts an existing checkout) |

Creation adopts an existing upstream branch with tracking; only when no
upstream counterpart exists does it create `dev/<slug>`. `NNN-*` and `review/*`
are reserved. A new development branch with no upstream pushes to `origin`
unless a remote is named.

**Rationale**: Observe review branches are local staging and must never be
pushed as themselves; author review branches are the PR head itself and must
push normally. Development branches are publishable and therefore must mirror
the remote name. SpecKit's `plan link` requires the spec directory basename to
equal the branch, so spec work cannot be prefixed.

**Alternatives considered**: `dev/` for every development branch (breaks
upstream naming and push intent); detached review HEAD (safe but prevents the
chosen fix-and-push workflow); prefixing spec branches (breaks the plan gate).

### D5. Ancestor overlay for configuration and instructions

**Decision**: Generate `<worktree-root>/opencode.json` (mode 600) plus a
`<worktree-root>/.opencode` directory linking the organization's `agents`,
`commands`, `skills`, `references`, `plugins` and `lib`. The config lists
absolute `instructions` (organization `AGENTS.md`, and a canonical repository's
local `AGENTS.md` when the worktree does not track one), the organization
plugins, merged MCP servers, and `worktree.directory`.

**Rationale**: Verified behavior:

- a worktree session shares the canonical repository's project ID, so worktrees
  are locations in one project;
- `opencode debug config` in a worktree showed only the global config and the
  worktree's own `.opencode` — no organization `opencode.json`, plugins, agents,
  commands, skills or MCP servers;
- a temporary `opencode.json` at the worktree root was discovered and its
  `instructions` merged;
- a temporary `.opencode` symlink at the worktree root made 32 organization
  agents visible in a worktree session, and removing it plus `opencode reload`
  cleared them.

A per-worktree copy was rejected because it drifts and multiplies refreshes. A
whole-`.opencode` symlink is the fallback, but it also shares `tmp`, `plans` and
`private-specs`, letting a review scope write organization state; explicit
links are safer.

### D6. Environment generated outside the checkout

**Decision**: Write the scope environment to
`<worktree-root>/.oczjflow/env/<repo_slug>-<slug>.sh` (mode 600), sourced after
the organization `session-env.sh`. It carries the scope role and an optional
`OCZJFLOW_KUBE_PROFILE`. Never source a file from inside the worktree.

**Rationale**: The organization `session-env.sh` already selects a cluster
profile from `OCZJFLOW_KUBE_PROFILE`, so no session renaming is needed. A pull
request can add `.opencode/env.sh` to the checkout; sourcing it would execute
untrusted code at tab creation.

**Alternatives considered**: a file inside each worktree (simple, unsafe); one
organization-wide environment (cannot vary the cluster per scope).

### D7. Shell tab and editor session are separate surfaces

**Decision**: The zellij tab is a **shell** with the scope directory and the
generated environment sourced. The OpenCode session is owned by the user's
editor client and is bound by directory and session ID. `worktree open` never
launches or creates an editor client by default; `--editor` is an explicit
opt-in, and `worktree adopt --session <id>` records an existing session.

**Rationale**: A tab is for shell commands, builds and logs, and it must not
compete with the editor client for the same conversation. Launching opencode in
the tab created a second client, died with the tab, and hid the shell output the
tab exists to provide. The sessions themselves survive a client exit and remain
resumable by ID.

**Alternatives considered**: launching `opencode --session` from the tab
bootstrap (rejected); creating a session automatically on `worktree open`
(rejected; the client owns session creation); one tab per editor session
(rejected; duplicates clients).

### D8. Tab reconciliation by directory, active-only by default

**Decision**: Match tabs to scopes by the pane's working directory from
`zellij action list-panes -t -j`. Create with
`zellij action new-tab --name ... --cwd ... -- bash -lc '<bootstrap>'`; close
with `zellij action close-tab -t <id>`. `tabs --worktrees` reconciles active
scopes; `--all` includes inactive ones; `--prune` closes tabs whose scope is
gone.

**Rationale**: Users rename tabs; names are a display artifact. Matching by cwd
keeps reconciliation correct. Creating tabs only for active scopes avoids a tab
for every stale worktree (five already exist in one repository).

**Alternatives considered**: name-based matching (breaks on rename); one tab per
worktree unconditionally (tab sprawl).

### D9. Review modes: observe and author

**Decision**: `worktree review <pr>` has two modes. `observe` fetches
`refs/pull/<n>/head`, creates or resets the local `review/pr-<n>` staging branch
only when the tree is clean, and refuses a push unless `--to-pr` targets the PR
head. `author` checks out the PR head branch itself: it adopts an existing
worktree when the branch is already checked out, otherwise creates a tracking
checkout from the fork remote; a normal push then updates the PR. The mode
defaults to `author` when the PR author equals the current user and `observe`
otherwise, with an explicit `--mode` override.

**Rationale**: Reviews are roughly half author reviews in this workspace.
Treating author-review as an escape hatch made the common case require
`--to-pr`, left the real author branch in a separate unregistered worktree, and
could not distinguish an observe scope from an author scope in status.

**Alternatives considered**: observe-only with `--to-pr` for authors (the
previous model); always using the PR head branch (unsafe for non-author
reviews); a detached HEAD (no fix/push workflow).

### D10. Privacy scanning accepts worktrees

**Decision**: `privacy_resolve_repo` resolves `--git-common-dir`; a worktree is
accepted when its common directory is the canonical repository's `.git` under
the org root. `PRIVACY_REPO` remains the worktree top so scans read the checked
out content.

**Rationale**: The installed hook already passes the worktree top; today the
resolver rejects it, so a commit from a worktree would be blocked by the tool
itself (reproduced).

**Alternatives considered**: scanning the canonical checkout instead (misses
the worktree's staged content); allowing any path (weakens the org boundary).

### D11. Plan integration

**Decision**: Add `speckit_worktree` to plan metadata. `plan promote
--create-worktree` creates `<speckit_branch>` in a scope with
`git worktree add -b`, leaving the canonical checkout on the integration
branch, and records both. `plan link` verifies the branch in the recorded
worktree when present, falling back to the canonical checkout for older plans.

**Rationale**: `plan link` must see the branch that owns the spec. Creating the
branch in the canonical checkout and then moving it to a worktree costs an
extra switch and creates a window where the branch is in the wrong place.

**Alternatives considered**: leaving plans unaware of worktrees (spec work in a
scope cannot be linked); requiring the canonical checkout to hold the branch
(blocks parallel work).

### D12. Untrusted pull-request content

**Decision**: The overlay and environment live outside the checkout. Before
opening a review scope with elevated permissions, detect tracked
`opencode.json`, `.opencode/`, `.claude/` or environment files added by the PR
and warn or refuse. Review scopes default to a restricted posture with push
denied unless `--to-pr` is explicit.

**Rationale**: OpenCode discovers project configuration and plugins from the
workspace; a malicious PR could otherwise execute a plugin or replace
instructions. This is a supply-chain boundary, not a convenience setting.

**Alternatives considered**: disabling project configuration globally (loses
repository instructions); trusting the PR (unacceptable).

## Verified behavior (2026-12-08)

- A session created at
  `/wip/worktrees/github.com/example-org/example-orgcontainer-openshell`
  received project ID `8d0068ff…`, the same project as the canonical
  `example-repo` checkout.
- `opencode debug config` in that worktree listed only the global config and
  `<worktree>/.opencode`.
- A temporary `opencode.json` at `/wip/worktrees/github.com/example-org/`
  was discovered; its absolute `instructions` entry merged into the effective
  configuration.
- A temporary `.opencode` symlink at that root exposed 32 organization agents;
  removal plus `opencode reload` removed them.
- `zellij action new-tab` supports `--name`, `--cwd` and an initial command;
  `close-tab -t` exists; `list-panes -j` reports `pane_cwd`.
- `privacy scan --repo <worktree>` fails with "repository is not under the org
  root"; git hooks and `info/exclude` resolve to the canonical `.git` and are
  shared.
- `opencode session list --format json` exposes `directory` and `projectId`.

## Deferred to tasks or later

- Maximum tab display length and abbreviation (display only; identity stable).
- Exact review agent profile (the requirement is the restricted posture).
- Whether `plan promote` creates a scope by default (opt-in first).
- Whether `worktree open` launches the editor or leaves a prepared shell.
