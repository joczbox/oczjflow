# Deferred follow-ups

Compiled 2026-12-09 when `002-worktree-scoped-sessions` was merged into `main`
(`933a2c4`) together with the `privacy status` fix (`4784ba9`). The workflow has
been working in practice (a live author-review loop on a real pull request), so
the items below are deliberately deferred rather than blocking. Tests at merge
time: 124 render, 29 privacy, all green.

Each item lists what, why it is deferred, and the suggested next action.
Identifiers that are local or internal are described, not reproduced.
Organization-specific items (F-005 through F-010) were moved to the owning
organizations' local notes; this file tracks only oczjflow and
organization-agnostic items.

## Publication and remotes

- **F-001 — GitHub pushes return 403; and the line was rewritten.** The public
  repository is reachable but push is denied with the current credentials, so
  everything since `583ff63` (branch gate, privacy archive, spec 001, spec 002,
  fleet rollouts, both history rewrites) is local-only. Note also that the
  2026-12-09 rewrites re-hashed the line: the server tip no longer descends
  from local `main`, so once credentials work again the push needs
  `--force-with-lease` (or a deliberate fresh import) — the public content is
  fully contained in local `main` as re-recorded ancestors.
  *Known residual (accepted 2026-12-09):* the local OpenCode project id
  `8d0068ff` remains in 11 history blobs — a local database row id with no
  standalone or exploitable value; the tip carries a placeholder.

- **F-002 — Internal `gogs` LAN mirror needs a re-push.** The line was
  rewritten on 2026-12-09 to remove internal identifiers, so the mirror's
  current tip no longer descends from local `main`; updating it requires a
  force-push (preferably `--force-with-lease`), after which the server should
  GC the now-unreachable pre-rewrite objects.

- **F-003 — LAN mirror history contains a kube-context example.** *Resolved
  2026-12-09.* The literal kube-context (an internal cluster API hostname)
  was scrubbed from the local history via `git filter-repo` (replaced with a
  placeholder), and the scanner's residual pattern match on the placeholder
  (`kind-example-repo`) is explicitly allowed in the local policy's `allow:`
  list. `oczjflow privacy scan --history` now reports 0 findings. The public
  GitHub repository never contained it. The LAN mirror's object store retains
  the pre-scrub objects until server-side GC runs; clones created before
  2026-12-09 keep their own copies. Rollback bundles retained at
  `~/oczjflow-backups/oczjflow-pre-f003-20261209.bundle` and
  `oczjflow-pre-scrub-20261209.bundle`.

- **F-004 — `privacy status` exit-code bug.** *Fixed in `4784ba9`*; listed for
  traceability. `status` now runs the bindings check to completion.

## oczjflow

- **F-011 — `worktree list` ROLE column overflow.** `review:author` (13 chars)
  exceeds the 7-char column; widen or truncate deliberately.

- **F-012 — Decide `worktree open --session`.** Whether child zellij sessions
  (editor client inside a tab) are ever wanted, given the shell/editor split.

- **F-013 — Add `worktree list --dirty` / `--unpushed`.** Auditability for
  review scopes that hold unpushed fixes.

- **F-014 — History scan performance.** `privacy scan --history` is
  O(commits × files) with a per-file `git show` (~1 minute here); optimise with
  `git log --name-only` or per-rev `git grep`.

- **F-015 — End-to-end acceptance run.** The workflow is validated by fixtures
  and a live author-review loop, not by a scripted acceptance pass across a
  fresh org.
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
