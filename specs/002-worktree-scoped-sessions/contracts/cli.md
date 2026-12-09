# CLI Contract: Worktree-Scoped Sessions

All commands extend `bin/oczjflow`. Existing command forms and output remain
compatible; the additions are a `worktree` command group and opt-in flags on
`tabs`. `<org>` accepts `<host>/<org>`, a bare org name, or an absolute path, as
today. `<scope>` accepts `<repo>@<slug>` or an absolute worktree path.

## Command group

### `worktree list`

```text
oczjflow worktree list <org> [--repo <repo>] [--json]
```

Prints one row per discovered worktree: scope, role (`review:author` or
`review:observe` for reviews), branch or `detached`, dirty marker, active
marker, and tab/session state. `--json` emits the array described below.
Discovery is `git worktree list --porcelain`; stale registry entries are
reported, not hidden.

### `worktree add`

```text
oczjflow worktree add <org> <repo> <slug>
    [--branch <branch>]
    [--new-branch <branch>]
    [--detach <ref>]
    [--base <ref>]
    [--role spec|dev]
    [--issue <n>]
    [--no-open]
```

`<slug>` is the scope identity (directory `<repo_slug>-<slug>`, tab
`<repo_slug>@<slug>`). Branch resolution, in order:

1. `--branch` adopts that branch, creating a local tracking branch when only a
   remote branch exists. Fails if it is checked out elsewhere.
2. `--new-branch` creates that branch from `--base` (default: the integration
   branch) after a clean-checkout check.
3. `--detach` checks out `<ref>` detached.
4. None of the above: adopt `origin/<slug>` when it exists; otherwise create
   `dev/<slug>` from the base. With `--issue <n>`, the created name is
   `dev/issue-<n>`.

Reserved names: `NNN-*` is spec-backed and requires `--role spec`; `review/*`
is created only by `worktree review`. A path that exists and is not a
registered worktree is an error. `--no-open` skips tab creation and does not
launch an editor.

### `worktree adopt`

```text
oczjflow worktree adopt <org> <repo>@<slug> [--mode author|observe] [--pr <n>] [--session <id>]
```

Records an existing, pre-oczjflow worktree in the registry, derives its role
from the branch, and generates its environment and overlay. `--mode` makes it a
review scope in the chosen mode; `--pr` records the pull-request number.
`--session` binds an existing editor session ID; it does not launch a client.

### `worktree review`

```text
oczjflow worktree review <org> <repo> <pr> [--mode author|observe] [--branch <name>] [--remote <r>] [--no-open]
```

Fetches `refs/pull/<pr>/head` from the selected remote (default `origin`) and
records the pull-request head remote and branch. Two modes:

- `observe` creates `<repo_slug>-pr-<pr>` with the local staging branch
  `review/pr-<pr>` (or `--branch <name>`). A dirty existing worktree is never
  reset without `--force`. Pushes require `--to-pr`.
- `author` checks out the pull-request head branch. If that branch is already
  checked out in a worktree, that worktree is adopted; otherwise a tracking
  checkout is created from the fork remote. Normal pushes update the pull
  request.

The mode defaults to `author` when the current user is the pull-request author,
otherwise `observe`; `--mode` overrides it.

### `worktree open`

```text
oczjflow worktree open <org> <scope> [--editor]
```

Ensures the tab exists **as a shell** with the scope directory, regenerates the
environment and overlay when their digests are stale, and prints the bound
editor session ID. It does not launch or create an editor client; the session
is resumed in the user's OpenCode client. `--editor` explicitly launches a
client in the tab (opt-in).

### `worktree close`

```text
oczjflow worktree close <org> <scope> [--force] [--delete-session] [--keep-worktree]
```

Closes the tab, removes the registry entry, and removes the worktree only when
the tree is clean or `--force` is given. The editor session is kept by default;
`--delete-session` deletes it through the editor API. `--keep-worktree` leaves
the checkout for manual handling.

### `worktree env`

```text
oczjflow worktree env <org> <scope>
```

Regenerates the environment and overlay outside the checkout and reports their
paths and digests. Used after an organization configuration change.

### `worktree push`

```text
oczjflow worktree push <org> <scope> [--remote <r>] [--branch <b>] [--to-pr]
```

Development scope: pushes to the branch upstream, or to `origin` when no
upstream exists. `author` review scope: pushes normally to the pull-request
head branch (its upstream, or the recorded head remote and branch). `observe`
review scope: refuses unless `--to-pr` is given, then pushes `review/pr-<n>` to
the recorded pull-request head remote and branch. Never pushes `review/pr-<n>`
under its local name.

## Extensions to existing commands

```text
oczjflow tabs <org> [--worktrees] [--all] [--prune]
oczjflow sessions <org> [--json]
oczjflow status <org>
```

- `tabs --worktrees` reconciles tabs for active scopes; `--all` includes
  inactive scopes; `--prune` closes tabs whose scope no longer exists. Without
  `--worktrees`, behavior is unchanged.
- `sessions` joins editor sessions to scopes by directory and reports busy or
  idle state.
- `status` gains `scopes` and `drift` sections; existing sections are unchanged.

## JSON shapes

`worktree list --json`:

```json
[
  {
    "scope": "example-repo@pr-1234",
    "repo": "example-repo",
    "repo_slug": "example-repo",
    "slug": "pr-1234",
    "path": "/wip/worktrees/github.com/example-org/example-repo-pr-1234",
    "role": "review",
    "review_mode": "observe",
    "branch": "review/pr-1234",
    "detached": false,
    "head": "0123456789abcdef",
    "dirty": false,
    "active": true,
    "tab": true,
    "session_id": "ses_example",
    "pr": 1234,
    "issue": null
  }
]
```

`sessions --json`:

```json
[
  {
    "id": "ses_example",
    "scope": "example-repo@pr-1234",
    "directory": "/wip/worktrees/github.com/example-org/example-repo-pr-1234",
    "title": "example-repo@pr-1234 review",
    "state": "busy",
    "project_id": "proj_example"
  }
]
```

`status --json`:

```json
{
  "org": "example-org",
  "session": "github.com:example-org",
  "scopes": [],
  "drift": [
    {"scope": "example-repo@pr-1234", "kind": "missing-tab"}
  ]
}
```

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | Usage or validation error (bad slug, reserved name, missing org/repo) |
| 2 | Conflict (branch checked out elsewhere, dirty close, path collision) |
| 3 | External failure (git, zellij, or editor command failed) |

Errors must name the conflicting branch and path, and the command that resolves
the situation. No error may print credentials, tokens, or environment values.

## Compatibility guarantees

- Existing `tabs`, `status`, `init`, `gen`, `plan`, `kube`, `privacy` and `spec`
  forms keep their current output and exit behavior.
- A repository with no scopes behaves exactly as before; no overlay or
  environment files are created until a scope is opened.
- The canonical checkout is never switched by a worktree command except where
  explicitly documented (`plan promote --create-worktree` leaves it on the
  integration branch).
