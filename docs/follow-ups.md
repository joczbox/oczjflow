# Deferred follow-ups

Compiled 2026-12-09 when `002-worktree-scoped-sessions` was merged into `main`
(`ba17726`) together with the `privacy status` fix (`a47169e`). The workflow has
been working in practice (the JEP #4242 author-review loop), so the items below
are deliberately deferred rather than blocking. Tests at merge time: 124 render,
29 privacy, all green.

Each item lists what, why it is deferred, and the suggested next action.
Identifiers that are local or internal are described, not reproduced.

## Publication and remotes

- **F-001 — GitHub pushes return 403.** The public repository is reachable but
  push is denied with the current credentials, so everything since `fa9f703`
  (branch gate, privacy archive, spec 001, spec 002, fleet rollouts, this merge)
  is local-only and the public repo is dozens of commits behind.
  *Deferred/blocked on:* credentials or repository-admin action.
  *Next:* resolve push access, push `main`, then confirm the public tree and
  any CI. Until then the public history is the stale pre-privacy state.

- **F-002 — Internal `gogs` LAN mirror is behind local `main`.** Local `main`
  is ahead of the LAN remote (the user pushes it manually; the last manual push
  landed `821ff87`). The merge adds the spec-002 delta.
  *Next:* push `main` to the LAN mirror when convenient.

- **F-003 — LAN mirror history contains a kube-context example.** 8 findings,
  all one class: `README.md` (lines ~225/230) contained a literal
  kube-context example `<kube-context redacted>`, introduced by
  `ea4437e` (`feat: add per-session pinned kubeconfigs`) and removed by
  `c995632` (`chore: remove private org and cluster identifiers from docs`).
  The public GitHub repository never contained those commits; the LAN mirror
  does, in historical objects only (current content is clean).
  *Deferred:* decision, not labour. Options: (a) accept the residual
  low-risk exposure, or (b) rewrite LAN history on a mirror with the verified
  bundle `~/oczjflow-backups/oczjflow-pre-rewrite-20261209-101900.bundle`
  (2026-12-09, all 18 refs) and force-push, coordinating all LAN clones first.
  Until decided, `privacy-last-scan.json` records `history findings=8`, which
  is accurate.

- **F-004 — `privacy status` exit-code bug.** *Fixed in `a47169e`*; listed for
  traceability. `status` now runs the bindings check to completion.

## example-org

- **F-005 — JEP #4242 review-fix commit is unpushed.** `42bdb68a`
  (`refactor(*): address theme-A review points`) is committed in the
  author-review worktree but not pushed to the fork; the PR is open and
  mergeable and had ~32 unresolved review threads at last fetch.
  *Next:* push with `oczjflow worktree push github.com/example-org
  example-repo@example-telemetry` (author review pushes
  normally), then work through the remaining threads and re-request review.

- **F-006 — ExampleOrg `main` is 49 commits behind `origin/main`.**
  *Next:* fast-forward local `main`; check whether
  `example-telemetry` needs a rebase to stay mergeable.

- **F-007 — Three stale worktrees need a decision.**
  `example-repo@001-incluster-log-scraping` (64 unmerged commits),
  `example-repo@olm-build` (detached, 3 dirty build artifacts, ~296 KB bundle —
  save the diff/bundle before any removal), and
  `example-repo@workspace-seed` (3 unmerged commits, distinct `localprivate`
  remote).
  *Deferred:* each is somebody's in-flight work; they must not be discarded.
  *Next:* adopt as registered scopes, archive their branches, or remove the
  worktrees after preserving the OLM artifacts.

- **F-008 — Stale local `review/pr-4242` branch.** The observe scope was
  closed (PR moved to the author-review worktree); the local branch has no
  unique commits.
  *Next:* `git branch -D review/pr-4242` in the canonical clone when
  convenient.

- **F-009 — Recurring truncation of the kind pin.**
  `.opencode/kube/kind.yaml` keeps shrinking to 44 bytes with 0 contexts
  (last mtime 2026-12-02) despite re-pinning; the shared-machine kubeconfig
  drifted to an unrelated current-context, so pinned sessions are exposed.
  *Deferred:* needs root-causing the writer (init/scaffold/kind config path).
  *Next:* find what truncates the file, fix it, then re-pin the example-repo
  kind context and verify survival before any kube-dependent work.

## ExampleOrg

- **F-010 — `0000000` lives on the feature branch.** The generated AGENTS.md
  refresh was committed on `example-feature-branch` to avoid touching active
  work; it belongs on `main` once the branch lands.
  *Next:* cherry-pick or merge to `main` after the branch is merged.

## oczjflow

- **F-011 — `worktree list` ROLE column overflow.** `review:author` (13 chars)
  exceeds the 7-char column; widen or truncate deliberately.

- **F-012 — Decide `worktree open --session`.** Whether child zellij sessions
  (editor client inside a tab) are ever wanted, given the shell/editor split.

- **F-013 — Add `worktree list --dirty` / `--unpushed`.** Auditability for
  review scopes that hold unpushed fixes (like F-005).

- **F-014 — History scan performance.** `privacy scan --history` is
  O(commits × files) with a per-file `git show` (~1 minute here); optimise with
  `git log --name-only` or per-rev `git grep`.

- **F-015 — End-to-end acceptance run.** The workflow is validated by fixtures
  and the live JEP loop, not by a scripted acceptance pass across a fresh org.
  *Next:* exercise `plan new → promote --create-worktree → work → push →
  close` end to end on a throwaway scope.

- **F-016 — Delete the merged branch.** `002-worktree-scoped-sessions` is fully
  merged (`git branch -d` works). Kept until the user confirms.

## Organisation hygiene

- **F-017 — Credential rotation.** Earlier workspace audits surfaced two
  outstanding rotations (an organisation-level app token and a global provider
  API-key fallback). Rotate both and verify no copies exist in commits or
  artifacts. Details tracked outside this file.

- **F-018 — Keep this file current.** Follow-ups should be resolved or re-dated
  as they move; stale entries here are worse than none.
