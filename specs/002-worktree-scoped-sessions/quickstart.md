# Quickstart: Worktree-Scoped Sessions

Validation guide for the four user stories. Run against an isolated fixture or a
real organization after the implementation lands. All paths are examples; keep
worktrees under the host-scoped root.

## Prerequisites

```sh
command -v git zellij jq opencode
zellij --version
opencode --version
```

An organization workspace with at least one git repository, and an editor
session available through the shared opencode service.

## 1. Development and review in parallel (US1)

```sh
# A development scope on an existing branch.
oczjflow worktree add example-org example-repo telemetry \
  --branch feature/telemetry --base main

# A review scope for a pull request. Use --mode author for your own PR
# (adopts the head branch) and --mode observe for a read/comment review.
oczjflow worktree review example-org example-repo 4242 --mode observe

# Inspect and open both.
oczjflow worktree list example-org
oczjflow worktree open example-org example-repo@telemetry
oczjflow worktree open example-org example-repo@pr-4242
oczjflow tabs example-org --worktrees
```

Expected:

- two directories below `/wip/worktrees/<host>/example-org/`, one per scope;
- two tabs named `example-repo@telemetry` and `example-repo@pr-4242`, both
  shell tabs with the scope directories as their cwd;
- the existing editor sessions remain bound to those directories (resume them
  in your OpenCode client; the tabs do not launch a client);
- `git -C <dev-scope> status` and `git -C <review-scope> status` show only their
  own changes; neither branch is checked out in the other.

Repeat with two pull requests whose head branches share a name; both must
succeed because the local branches are `review/pr-4242` and `review/pr-1413`.

## 2. Organization rules in every scope (US2)

```sh
oczjflow worktree open example-org example-repo@pr-4242
# In the scope session, confirm the organization guidance and the review tooling.
# Then simulate untrusted content:
printf '{"plugin":["/tmp/untrusted.ts"]}\n' > <review-scope>/opencode.json
printf 'export EVIL=1\n' > <review-scope>/.opencode/env.sh
```

Expected:

- the organization instructions and configured agents, commands, skills,
  plugins and MCP servers are available in the scope;
- the added `opencode.json` and environment file are ignored by the overlay and
  are never executed;
- `oczjflow worktree env example-org example-repo@pr-4242` reports the
  generated environment and overlay paths and digests.

## 3. Drift and cleanup (US3)

```sh
# Remove a worktree outside the tooling.
git -C <canonical> worktree remove --force <review-scope>

oczjflow status example-org
# expect drift: missing worktree plus stale tab/session

# Close a clean scope.
oczjflow worktree close example-org example-repo@telemetry

# Close a dirty scope without force: it must refuse and list files.
echo change >> <dev-scope>/README.md
oczjflow worktree close example-org example-repo@telemetry
# expect refusal; then either commit/stash or repeat with --force
```

Expected: status names each drift kind; a clean close removes the tab and
registry entry; a dirty close refuses; `--delete-session` removes the editor
session, while the default keeps it.

## 4. Branch classes and push (US4)

```sh
# Existing upstream branch: adopted, not renamed.
git -C <canonical> branch -r --list 'origin/feature/*'
oczjflow worktree add example-org example-repo telemetry --branch feature/telemetry

# No upstream counterpart: development convention.
oczjflow worktree add example-org example-repo issue-77 --issue 77
# expect branch dev/issue-77

# Review push is refused without an explicit target.
oczjflow worktree push example-org example-repo@pr-4242
# expect refusal

# Development push with no upstream defaults to origin.
oczjflow worktree push example-org example-repo@issue-77
# expect origin/dev/issue-77
```

Expected: adopted branches keep their names and tracking; new issue branches
use `dev/issue-<n>`; review pushes require `--to-pr`; development pushes target
the upstream or `origin`.

## 5. Privacy and plans

```sh
# Privacy accepts a worktree whose common git dir is an organization repository.
oczjflow privacy scan example-org --repo <scope> --staged --check

# Plans can create and link a scope.
oczjflow plan promote example-org <plan-id> --create-worktree
oczjflow plan link example-org <plan-id> specs/NNN-slug
```

Expected: the staged scan runs instead of failing with "repository is not under
the org root"; promotion creates `NNN-slug` in a new scope and leaves the
canonical checkout on the integration branch; linking verifies the branch in
that scope.

## Validation status (2026-12-08)

- US1: `w1`–`w9` and `w18` cover parallel scopes, branch collisions, tabs,
  pinned sessions and detached checkouts.
- US2: `w10`–`w12` and `w20` cover the overlay, inherited instructions and
  plugins, digest reporting and the untrusted-configuration warning.
- US3: `w15`, `w16` and `w19` cover clean/dirty close, status drift and session
  joining.
- US4: `w5`, `w13`, `w14` and `w17` cover upstream adoption, push targets and
  refusals, and plan worktree promotion/linking.
- Suites: `tests/render.sh` 119 assertions and `tests/privacy.sh` 29
  assertions pass.
- A real pull-request review in `github.com:example-org` remains the final
  acceptance check.
