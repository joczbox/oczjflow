# oczjflow — org-centric zellij workflow

Generalizes the per-organization zellij + opencode workflow so it can be
applied to any organization on any git hosting service (github.com,
codeberg.org, gitlab.com, gogs, ...).

## The workflow it encodes

- Repositories live under `/wip/src/<host>/<org>/<repo>` (e.g.
  `/wip/src/github.com/example-org/example-repo`,
  `/wip/src/codeberg.org/<org>/<repo>`).
  Two layouts are supported: a plain org root whose immediate subdirectories are
  independent clones, or an org root that is itself a git repository whose
  repositories are submodules.
- One zellij session per org, named with the fully qualified `<host>:<org>`
  (scp-style, e.g. `github.com:example-org`) so same-named orgs on different hosting
  services never collide — zellij forbids '/' in session names, so ':' is the
  separator; `oczjflow` requires `<host>/<org>` (slash form) to address an
  org whose name exists on multiple hosts.
- Tab `organization` (rooted at the org root) for org-wide work; one tab per
  repository, named after its path below the org root (`apps/Widget` in a
  repository layout) and rooted at it.
- Worktrees live outside the org root at `/wip/worktrees/<host>/<org>/` and are
  worked on from the repository's tab with `git -C <worktree>`.
- Agents (opencode) discover the rules from an `AGENTS.md` at the org root;
  the file contains the full tab-creation and command-execution procedure, so
  the setup is self-healing — no static zellij layout files are maintained.
- Work scripts live in the tab workspace's `.opencode/scripts/` and are
  `cat`-ed before execution.

## Usage

```sh
export OCZJFLOW=/path/to/oczjflow

# Preview the rendered AGENTS.md for an org (no files written)
$OCZJFLOW/bin/oczjflow gen example-org

# Install/refresh AGENTS.md at the org root (backs up any existing one)
$OCZJFLOW/bin/oczjflow init example-org

# Ensure the zellij session exists and every repo tab is present
$OCZJFLOW/bin/oczjflow tabs example-org

# Drift report: session/tab/AGENTS.md vs the clones on disk
$OCZJFLOW/bin/oczjflow status example-org

# GitHub session scaffolding only (no AGENTS.md write) — for orgs whose
# AGENTS.md is hand-written rather than oczjflow-generated
$OCZJFLOW/bin/oczjflow scaffold example-org
```

`<org>` is resolved in one of three ways:

- a bare org name, searched under every host directory under the source root
  (`<src-root>/<host>/<org>`, for example `github.com`, `codeberg.org`,
  `gogs`, or a custom host directory); it must match exactly one or the command
  errors and lists the matches

The zellij session name (`<host>:<org>`) is not an argument form; use
`<host>/<org>` when addressing an org.
- `<host>/<org>`, e.g. `codeberg.org/forgejo`
- an absolute org-root path

The host-root prefix defaults to `/wip/src` and can be overridden with the
`OCZJFLOW_SRC_ROOT` environment variable — `tests/render.sh` uses this to run
against an isolated fixture tree. Pitfall to be aware of when testing: `HOST`
is derived from the org path below the source root, so a fixture created
under `/wip/src/github.com/...` resolves to `github.com` even when you meant
to test a non-github org — always point `OCZJFLOW_SRC_ROOT` at a scratch tree
in that case.

### Organization layouts

The layout is detected, not configured:

| Layout | Detection | Repositories in scope |
| --- | --- | --- |
| plain | no `.git` at the org root, or it resolves to another repository | immediate subdirectories that contain `.git` |
| repo | `git -C <org-root> rev-parse --show-toplevel` is the org root | parent index gitlinks (`git ls-files --stage`, mode `160000`) |

In a repository layout every repository below the org root is a submodule
recorded in the parent index. Plain clones are not supported there: a
non-gitlink repository (for example a parked clone at `libs/widget-ui`) is out of
scope, and `status` reports it as a stray. Nested submodules are not descended
into — a gitlink inside a submodule belongs to that submodule.

Uninitialized gitlinks are omitted from `repos` and from tab creation (zellij
cannot root a tab in a missing directory) and reported by `status`; oczjflow
never runs `git submodule update` itself.

Naming:

- Tab names are the repository path verbatim, so `apps/Widget` is a tab name.
- Filesystem artifacts use a slug with `/` replaced by `--`: `apps--Widget`.
  The rendered `AGENTS.md` defines `slug` in a repository layout and uses it for
  `dump-screen` paths and worktree directory names.

`.oczjflow-ignore` patterns are matched against the repository path relative to
the org root, so `^SDL$` excludes only the top-level `SDL`, while `^libs/`
excludes every repository below `libs/`.

Tracked org-root files are never untracked automatically. In a repository
layout, `init` writes `AGENTS.md` and `opencode.json` even when they are
tracked, reports that the change will appear in `git status`, and keeps
`.opencode/`, `.oczjflow-ignore`, `.oczjflow-github` and `AGENTS.md.bak-*` in
`.git/info/exclude`.

### Excluding clones

List exclusion patterns (one per line, `grep -E` syntax, matched against the
repository path relative to the org root; in a plain layout paths are directory
names) in `<org-root>/.oczjflow-ignore`. Blank lines and `#` comments are
skipped. Typical use: backup checkouts such as `example-org.orig.021122`:

```sh
echo '\.orig\.' > /wip/src/github.com/example-org/.oczjflow-ignore
```

### Per-session GitHub token

For `github.com` orgs, the generated AGENTS.md documents a workspace-local token
so `gh auth login` in another session cannot change what this workspace uses.
`oczjflow init <org>` scaffolds `<org-root>/.opencode/session-env.sh` (600) and
`<org-root>/.opencode/ghconfig/` (700) but never writes a token; create
`<org-root>/.opencode/tmp/gh.env` (600, `GH_TOKEN=...`) yourself, then source
`session-env.sh` in each tab. `oczjflow status <org>` reports whether the files
exist and whether the token still authenticates. See
`templates/session-gh-token.md.tmpl` for the full contract.

#### Workspaces hosted elsewhere but pushing to GitHub

The token contract is on by default only for `github.com` orgs. If a workspace's
clones are hosted on another service (gogs, GitLab, ...) but one of its
repositories has a `github.com` remote, opt in explicitly:

```sh
$OCZJFLOW/bin/oczjflow init <host>/<org> --github     # or: scaffold ... --github
```

`--github` writes `<org-root>/.oczjflow-github`; from then on
`gen`/`init`/`scaffold`/`status` treat the workspace as GitHub-token-enabled —
the generated AGENTS.md gains the token section and scaffold creates
`session-env.sh`. Remove the marker file to return to the default.
### Worktree scopes

A worktree is a first-class scope: its own directory, branch, zellij tab and
opencode session. Use one when a second branch must be checked out while the
canonical clone stays on the integration branch, for example a development task
next to a pull-request review.

```sh
$OCZJFLOW/bin/oczjflow worktree add <org> <repo> <slug> \
  [--branch <b> | --new-branch <b> [--base <ref>] | --detach <ref>] [--issue <n>] [--no-open]
$OCZJFLOW/bin/oczjflow worktree adopt <org> <repo>@<slug> [--mode author|observe] [--pr <n>] [--session <id>]
$OCZJFLOW/bin/oczjflow worktree review <org> <repo> <pr> [--mode author|observe] [--branch <name>] [--no-open]
$OCZJFLOW/bin/oczjflow worktree open <org> <repo>@<slug> [--editor]
$OCZJFLOW/bin/oczjflow worktree close <org> <repo>@<slug> [--force] [--delete-session]
$OCZJFLOW/bin/oczjflow worktree list <org> [--json]
$OCZJFLOW/bin/oczjflow worktree push <org> <repo>@<slug> [--to-pr]
$OCZJFLOW/bin/oczjflow sessions <org> [--json]
$OCZJFLOW/bin/oczjflow tabs <org> --worktrees [--all] [--prune]
```

Identity and naming:

- scope `<repo-slug>@<slug>`; directory `<worktree-root>/<repo-slug>-<slug>`;
  tab `<repo-slug>@<slug>`; session title `<repo-slug>@<slug> <role>`.
- the slug defaults to the branch with `/` replaced by `-` and can be
  overridden; directory and tab names are independent of the branch name.
- branch classes: spec `NNN-slug`, development `dev/<slug>` (or an existing
  upstream branch, adopted with tracking), and review.
- review modes: `observe` uses a local `review/pr-<n>` staging branch and
  pushes only with `--to-pr`; `author` uses the pull-request head branch
  (adopting an existing checkout) and pushes normally. The mode defaults to
  `author` when you are the pull-request author and `observe` otherwise; pass
  `--mode` to override.
- a new development branch with no upstream pushes to `origin`; an observe
  review push requires `--to-pr` and targets the pull-request head, never
  `review/pr-<n>`.

Inheritance and isolation:

- a generated `<worktree-root>/opencode.json` plus `.opencode` links give every
  scope the organization instructions, agents, commands, skills, plugins and
  MCP servers. Checked-out content cannot replace that overlay.
- the generated environment under `<worktree-root>/.oczjflow/env/` is sourced by
  the tab after the organization environment and carries the scope role and an
  optional kube profile. A file inside a checkout is never sourced.
- `worktree open` prepares the tab as a **shell** and prints the bound editor
  session ID. It does not launch an editor client: OpenCode sessions live in
  your existing OpenCode client and are bound with `worktree adopt --session`
  or by creating the session at the scope directory. `--editor` is an explicit
  opt-in to launch one in the tab.
- `sessions` joins opencode sessions to scopes by directory and reports busy or
  idle state, filtered to the organization and its worktrees.
- `tabs --worktrees` reconciles tabs by working directory (not by name);
  `--all` includes inactive scopes and `--prune` closes tabs for removed ones.

### Worktrees and opencode

opencode discovers worktrees **per project**, and a project's canonical directory
must itself be a git repository. In a plain layout the org root is not a
repository, so a session rooted at `/wip/src/<host>/<org>` sees no worktrees —
`/worktrees` reflects the current session's project only. In a repository layout
the org root is itself a project, so its own worktrees are listed under
`organization`, and each submodule is a separate project.

Worktree directory names use the repository slug in a repository layout
(`apps--Widget-<role>`). A submodule worktree changes the parent gitlink only
after the change is committed in the submodule's main checkout and then in the
parent; `git submodule update` in the parent does not move a worktree. Worktree
results are also cached: worktrees created or moved with plain
`git worktree add|move` do not appear until the cache is refreshed.

```sh
# refresh and list the worktrees of every repository in scope
$OCZJFLOW/bin/oczjflow worktrees example-org
```

Run it after `git worktree add`, `git worktree move`, or `git worktree remove`.
To get the `/worktrees` TUI view, use a session rooted at the repository clone
rather than the org root.

`oczjflow init` and `oczjflow scaffold` also set `worktree.directory` in the
org-root `opencode.json` to `/wip/worktrees/<host>/<org>`, so worktrees created
by opencode land in the same host-scoped scheme. The merge only applies when
`worktree.directory` is absent: existing values are never overwritten, other
settings are preserved, and non-JSON (JSONC-with-comments) files are skipped
with a warning.

### Cluster access (pinned kubeconfig)

`~/.kube/config` is shared, and its `current-context` is machine-global mutable
state: one `kubectl config use-context` anywhere repoints every session. For any
workspace that talks to a cluster, pin a private, single-context kubeconfig and
export `KUBECONFIG` from `session-env.sh`; this is what `make`, scripts, and
nested shells honour, unlike a `--context` flag.

```sh
$OCZJFLOW/bin/oczjflow kube pin <org> --context <context> \
  [--profile <name>] [--source <kubeconfig>] [--server <url>] \
  [--server-match <glob>] [--session <name>] [--set-default] [--force]

$OCZJFLOW/bin/oczjflow kube adopt <org> [--profile <name>] [--force]
$OCZJFLOW/bin/oczjflow kube list <org>
$OCZJFLOW/bin/oczjflow kube status <org>
$OCZJFLOW/bin/oczjflow kube check <org> [--profile <name>]
```

Files, all local under the org root:

```text
.opencode/kube/<profile>.yaml      # 600; exactly one context
.opencode/kube/<profile>.env       # expected context and server
.opencode/kube/default             # default profile
.opencode/kube/sessions/<session>  # zellij session -> profile
.opencode/scripts/check-kube-context.sh
.opencode/session-env.sh           # managed BEGIN/END oczjflow-kube block
```

Profile selection is: `OCZJFLOW_KUBE_PROFILE`, then the
`ZELLIJ_SESSION_NAME` mapping, then `default`. This allows two sessions of the
same org to use different clusters.

The generic check script enforces five things before a mutating command:

1. `KUBECONFIG` is set and is not the shared `~/.kube/config`
2. the file has no group/other permissions (600 or 400)
3. the file contains exactly one context
4. `current-context` matches `OCZJFLOW_KUBE_CONTEXT`
5. the server matches `OCZJFLOW_KUBE_SERVER` or
   `OCZJFLOW_KUBE_SERVER_MATCH`

Examples:

```sh
# OKD (stable server)
oczjflow kube pin <host>/<org> \
  --context '<okd-context>' \
  --profile okd --session '<host>:<org>' --set-default

# kind (dynamic localhost port, so match the host:port shape)
oczjflow kube pin <host>/<org> \
  --context '<kind-context>' --profile kind \
  --server-match 'https://127.0.0.1:*' \
  --session '<host>:<org>' --set-default
```

The kubeconfigs embed credentials. Keep the directory at 700 and the files at
600; never commit them or paste them into an issue or prompt. `kube pin` never
touches `~/.kube/config`.

`kube pin` also maintains a `<!-- BEGIN oczjflow-kube -->` section **outside**
the oczjflow-owned AGENTS.md region, so `init` preserves it.

### Privacy and publication

Public projects must not publish local network configuration, personal
identifiers, or binding values. Policy lives at
`<org-root>/.opencode/privacy.yml` (local, mode 600, never committed);
`templates/privacy.example.yml` documents the schema.

```sh
$OCZJFLOW/bin/oczjflow privacy init <org> --mode public|private|summary
$OCZJFLOW/bin/oczjflow privacy scan <org> --repo <path> --staged --check
$OCZJFLOW/bin/oczjflow privacy install-hook <org> --repo <path>
$OCZJFLOW/bin/oczjflow privacy status <org> --repo <path>

$OCZJFLOW/bin/oczjflow spec bind <org> <spec-id> [--env <name>]
$OCZJFLOW/bin/oczjflow spec render <org> <spec-id> [--env <name>]
$OCZJFLOW/bin/oczjflow spec publish <org> <spec-id> [--mode <mode>]
```

- `public`: sanitized specs are committed and public history is canonical.
- `private`: specs stay in the private annex; only a sanitized summary may be
  public.
- `summary`: sanitized summaries live under `docs/specs/`.

The private annex is a **separate clone**, not a submodule. Public specs use
`${PLACEHOLDER}` values; private bindings hold per-environment values and are
never committed. `spec render` writes a mode-600 local copy under
`.opencode/tmp` for agents.

`privacy install-hook` installs `pre-commit` and `commit-msg` checks; the
pull-request workflow in `.github/workflows/privacy.yml` is the CI backstop.
History rewrites require a verified `git bundle --all` backup and run on a
mirror with `git filter-repo`.

See [`docs/privacy.md`](docs/privacy.md) for the full policy, publication, and
history checklist.

### AGENTS.md ownership

`oczjflow init` owns a delimited region of the org-root `AGENTS.md`:

```text
<!-- BEGIN oczjflow -->
...generated content...
<!-- END oczjflow -->
```

It replaces **only** that region and preserves everything outside it. This
coexists with tools that append to the same file:

- **External convention-pack tooling** may append a `## Convention Packs`
  section at EOF, after the oczjflow region; it is idempotent by heading
  presence.
- **SpecKit agent-context** owns its own delimited block
  (`<!-- SPECKIT START -->` / `<!-- SPECKIT END -->`) and replaces that block in
  place, also outside the oczjflow region.

`uf init` -> `oczjflow init` -> `uf init` therefore leaves both tools' content
intact. `oczjflow status` parses only the oczjflow region for staleness and
reports how many lines outside the region are preserved.

Adoption on `init` (always backed up first, three newest backups kept):

| Existing file | `ownership:` | Behaviour |
| --- | --- | --- |
| Has BEGIN/END markers | `region` | Replace the region, preserve prefix/suffix |
| No markers; prefix is provably oczjflow-generated (stamp or generated H1) | `legacy` | Replace the old rendered content, keep uf/Speckit blocks as suffix |
| No markers; no proof the prefix is generated (for example a hand-written guide that `uf` appended to) | `foreign` | Preserve the whole file as a prefix and append the region |
| Does not exist | `fresh` | Write the region |

`legacy` discards everything before the first uf/Speckit block, so it requires
proof that the prefix really is an oczjflow render. A hand-written `AGENTS.md`
that merely contains a `## Convention Packs` section is therefore treated as
`foreign` and kept intact.

Do not hand-edit inside the markers; put project-specific content outside them
(or in a separate file included by your agent tooling).

### Plans and SpecKit

Ideation and pre-spec planning happen in one org-wide, local-only directory:

```text
<org-root>/.opencode/plans/plan-0001-plan-workflow.md
```

- Files are `plan-NNNN-slug.md` with an org-global four-digit id.
- One file per effort; revise it in place and append to `## Revision history`.
  There are no `-revised`, `-CORRECTED`, or `-progress` siblings.
- Front matter records `status`, `target`, `speckit_root`, `speckit_branch`,
  and the resulting `spec`. Status is `draft`, `ready`, `promoted`,
  `superseded`, or `abandoned`.
- Plans are never committed. Promotion into a committed spec is the durability
  boundary; the spec must not depend on the local plan file.

```sh
$OCZJFLOW/bin/oczjflow plan new <org> --target <repo|organization> --slug <slug>
$OCZJFLOW/bin/oczjflow plan list <org> [--status ready]
$OCZJFLOW/bin/oczjflow plan ready <org> <plan-id>
$OCZJFLOW/bin/oczjflow plan promote <org> <plan-id> [--create-branch [--base <ref>] | --branch <name>]
$OCZJFLOW/bin/oczjflow plan link <org> <plan-id> specs/NNN-slug
```

A brief separates behaviour from implementation:

- `## Spec Input` — user scenarios, functional requirements, success criteria.
  This is the only section fed to `/speckit.specify`.
- `## Technical Notes` — approach, dependencies, risks. This is fed to
  `/speckit.plan`.

`plan promote` resolves the SpecKit root (the org root for a repository layout
with `.specify`; otherwise the target repository), requires `.specify` to exist,
and enforces the branch contract: the specification, its plan, its tasks, and
the implementation all belong on a SpecKit feature branch named `NNN-slug`.
Promotion refuses `main`, `master`, a detached HEAD, and any branch that does
not match `NNN-slug`. On `main`, pass `--create-branch` to allocate the next
global number and create `NNN-<plan-slug>` from the integration branch (or from
`--base <ref>`); `--branch <name>` selects an existing feature branch. The
selected branch is recorded as `speckit_branch`.

It deliberately tells the agent **not** to pass `--number`: omitting it makes
`create-new-feature.sh` allocate from the global maximum, avoiding duplicate
`001-` spec numbers. `plan link` then records the spec directory and marks the
plan `promoted` only when the current branch name equals the spec directory's
basename; it refuses `main` and any mismatch. A specification created on `main`
therefore cannot be relinked to a feature branch after the fact.

Existing plans are adopted on touch; there is no bulk migration.

## Tests

```sh
bash tests/render.sh
```

Regression tests for the render/init pipeline: GitHub-only token section,
placeholder substitution, byte-for-byte shell-snippet survival (`\n` escapes
and line continuations), host-qualified worktree paths, init idempotency,
and backup behavior — all against an isolated `mktemp -d` fixture.

## Layout

```text
oczjflow/
├── bin/oczjflow                    CLI entry point
└── templates/
    ├── AGENTS.md.tmpl              parameterized workflow document
    └── session-gh-token.md.tmpl    per-session GitHub token contract (github.com only)
```

## Adding a repository to an existing org

Clone it under the org root, then re-run `oczjflow init <org>` (refreshes the
AGENTS.md table) and `oczjflow tabs <org>` (creates the missing tab). This
matches the "when another repository is cloned" instruction embedded in the
generated AGENTS.md.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for the
full text. Standalone source files carry an
`SPDX-License-Identifier: Apache-2.0` header; the GitHub token section
template is a document fragment and is covered by the LICENSE and the SPDX
header of the document that embeds it (`templates/AGENTS.md.tmpl`).
