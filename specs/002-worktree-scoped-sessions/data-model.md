# Data Model: Worktree-Scoped Sessions

## Overview

A scope is a directory-backed working copy plus the metadata and generated files
that make it usable. Git remains authoritative for existence, branch and HEAD;
the registry only records intent and generated state.

## Entities

### WorkScope

| Field | Type | Source | Constraints |
|---|---|---|---|
| `org` | string `host/org` | resolver | Must resolve to an existing org root |
| `repo` | string | git/config | Relative repository path below the org root |
| `repo_slug` | string | derived | Repository path with `/` → `--` |
| `slug` | string | user/default | `^[a-z0-9]+(-[a-z0-9]+)*$`, ≤ 64 characters, unique per repository |
| `path` | absolute path | derived | `<worktree-root>/<repo_slug>-<slug>`; must not exist unless it is a registered worktree |
| `branch` | string \| null | git | Exactly one of `branch` or `detached_head` |
| `detached_head` | commit \| null | git | Set when `branch` is null |
| `head` | commit | git | Current HEAD of the worktree |
| `role` | enum `spec` \| `dev` \| `review` | registry/derived | Branch class must agree with the role |
| `pr` | integer \| null | registry | Required for `review`, forbidden otherwise |
| `issue` | integer \| null | registry | Optional for `dev` |
| `base` | revision \| null | registry | Recorded when the branch was created here |
| `created` | date | registry | ISO date |
| `active` | boolean | derived | Explicitly opened or has a recorded editor session |

Validation rules:

- A branch must not be checked out in another worktree; creation fails with the
  existing location.
- `role=spec` requires a branch matching `^[0-9]{3}-[a-z0-9-]+$` and must match
  the specification directory basename.
- `role=review` requires `pr` and a branch matching `^review/pr-[0-9]+$`.
- `role=dev` rejects reserved `NNN-*` and `review/*` branches.
- `path` must not traverse outside the worktree root.

### ScopeRegistryEntry

Stored at `<worktree-root>/.oczjflow/worktrees/<repo_slug>-<slug>.json`, mode
600.

| Field | Type | Required | Notes |
|---|---|---|---|
| `path` | absolute path | yes | Key; must equal the discovered worktree |
| `role` | enum | yes | `spec`, `dev`, `review` |
| `pr` | integer \| null | no | Review only |
| `issue` | integer \| null | no | Development only |
| `base` | revision \| null | no | Creation base |
| `push_remote` | string \| null | no | Explicit or upstream-derived |
| `push_branch` | string \| null | no | Remote branch name when it differs |
| `session_id` | string \| null | no | `ses_…` editor session |
| `created` | date | yes | Creation date |
| `overlay_digest` | string \| null | no | Last generated overlay digest |
| `env_digest` | string \| null | no | Last generated environment digest |

A registry entry whose `path` is not a live worktree is **stale**, never
authoritative. Missing entries are adopted: role is derived from the branch
(`NNN-*` → spec, `review/pr-*` → review with the number, otherwise dev).

### ScopeEnvironment

Generated at `<worktree-root>/.oczjflow/env/<repo_slug>-<slug>.sh`, mode 600.

| Field | Meaning |
|---|---|
| `OCZJFLOW_SCOPE` | `<repo_slug>@<slug>` |
| `OCZJFLOW_SCOPE_ROLE` | `spec`, `dev`, or `review` |
| `OCZJFLOW_KUBE_PROFILE` | Optional per-scope cluster profile |
| `PATH` export | Optional scope-local bin directories |

Rules: generated outside the checkout; loaded after the organization
environment; never read from a path inside the worktree.

### ScopeOverlay

Generated at `<worktree-root>/opencode.json` plus
`<worktree-root>/.opencode/` links.

| Field | Meaning |
|---|---|
| `instructions` | Absolute organization `AGENTS.md`; canonical repository local `AGENTS.md` when the worktree does not track one |
| `plugin` | Absolute organization plugin paths |
| `mcp` | Merged organization and canonical repository MCP servers |
| `worktree.directory` | Absolute host-scoped worktree root |
| `.opencode/{agents,commands,skills,references,plugins,lib}` | Links to organization directories |

Rules: mode 600 config; no secret values; regenerated when the source digest
changes; checked-out content cannot modify it.

### BranchClass

| Field | Type | Notes |
|---|---|---|
| `kind` | `spec` \| `dev` \| `review` | Determines naming and push rules |
| `name` | string | Local branch, or empty for detached |
| `upstream` | string \| null | `remote/branch` when tracked |
| `push_remote` | string | Upstream remote, or `origin` for a new development branch |
| `push_branch` | string | Upstream branch, PR head branch for review, or the local name |

| Kind | Name rule | Default push |
|---|---|---|
| spec | `^[0-9]{3}-[a-z0-9-]+$` | Branch's upstream or `origin` |
| dev | Existing upstream name, else `^dev/[a-z0-9-]+$` | Upstream, else `origin` |
| review | `^review/pr-[0-9]+$` | PR head remote/branch, only with an explicit target |

### EditorSession

| Field | Type | Notes |
|---|---|---|
| `id` | `ses_…` | Stable session identity |
| `directory` | absolute path | Must equal the scope path |
| `title` | string | `<repo_slug>@<slug> <role>` |
| `project_id` | hash | Shared with the canonical repository |
| `state` | `busy` \| `idle` | From the session time fields |
| `outcome` | string \| null | Last reported outcome |

## State Transitions

```text
absent
  └─ create ──────────────► registered
registered
  └─ open ────────────────► active
active
  ├─ refresh (clean) ─────► active (updated)
  ├─ refresh (dirty) ─────► active (refused)
  ├─ drift detected ──────► drifted
  └─ close ───────────────► closed (tab removed, session kept/deleted)
drifted
  ├─ reconcile ───────────► active
  └─ close --force ───────► closed
closed
  └─ remove worktree ─────► absent (registry entry removed)
```

Drift states: missing worktree, missing tab, missing editor session, stale
overlay digest, missing environment file, branch checked out elsewhere.

## Example registry entry

```json
{
  "path": "/wip/worktrees/github.com/example-org/example-repo-pr-1234",
  "role": "review",
  "pr": 1234,
  "issue": null,
  "base": "main",
  "push_remote": "origin",
  "push_branch": "feature/telemetry",
  "session_id": "ses_example",
  "created": "2026-12-08",
  "overlay_digest": "sha256:…",
  "env_digest": "sha256:…"
}
```

## Example scope environment

```sh
export OCZJFLOW_SCOPE='example-repo@pr-1234'
export OCZJFLOW_SCOPE_ROLE='review'
export OCZJFLOW_KUBE_PROFILE='kind'
```
