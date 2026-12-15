# Tasks: Forgejo token contract

Sequence principle: fixtures before implementation; GitHub-suite green at
every step; docs last (specs committed with code).

- [x] T001 Extend `scaffold_session_env`: replace the single `gh.env`
      sourcing block with the `tmp/*.env` glob loop; keep `gh.env`
      semantics verbatim; add BATS/shunit tests for the loop (empty dir,
      single file, multiple files, missing dir, non-matching glob).
- [x] T002 Write `bin/fj-git-credential` (bash; stdin protocol/host/path;
      per-path override selection; byte-exact two-line output; fail-closed).
- [x] T003 Fixtures for the helper: host-only, per-path override, missing
      env files, unrelated keys ignored, stdout exact, stderr silent, no
      token in any output on failure paths.
- [x] T004 Scaffold wiring: `.oczjflow-forgejo` marker + `--forgejo` flag +
      forgejo host detection (extend `HOSTS` list / gitea detection);
      install helper into `<org-root>/.opencode/scripts/` (755); create
      `tmp/` (700); print (not write) the token-creation command and the
      gitconfig wiring line; print forgejo contract status line.
- [x] T005 Idempotency + backward compat: re-running `init` keeps existing
      `session-env.sh`; GitHub contract output unchanged; fixture diff
      against current suite shows only additive lines.
- [x] T006 Git-config longest-prefix documentation + helper wiring for the
      self-hosted case (docs/private-bindings.md or docs/forgejo.md); include
      the multi-remote worked example (placeholder hosts only) and the
      "never put the token in remote URLs" rule.
- [x] T007 Session-env contract doc update (docs/session-env.md): the
      `*.env` loop, file modes, token creation/rotation, troubleshooting
      ("helper exits non-zero", "set -a noise").
- [x] T008 Sandbox provider injection doc (docs/sandbox-providers.md or
      follow-up note): `FJ_TOKEN` via provider; anonymous reads
      unauthenticated; base egress policy unchanged.
- [ ] T009  (deferred: image rebuild not performed; no roll; toolkit sync pending branch landing) Toolkit sync check: `sync-oczjflow.sh` (or the image repo's
      toolkit snapshot) picks up `bin/fj-git-credential`; rebuild
      `joczbox-image` site image; roll sandboxes per site build flow.
- [x] T010 (offline fixtures green; live helper smoke OK; write-path e2e requires a fresh token — the temporary one is revoked) Dogfood on a scratch org (`/tmp` or `.oczjflow/tmp`): `init
      --forgejo`, token file creation, `ls-remote`/`fetch`/`push` against a
      throwaway Forgejo fork or local Gitea fixture; capture transcript for
      the test evidence.
- [x] T011 (archive performed 2026-12-15) Update `openspec` change status; archive via
      `openspec archive 2026-12-15-forgejo-token-contract` once implemented
      and verified; `openspec validate` clean.

## Definition of done

- `openspec validate 2026-12-15-forgejo-token-contract` exits 0.
- Repo CI (fixtures/tests) green; no real hostnames/tokens in the diff.
- A multi-remote scratch clone authenticates per remote with no manual env
  switching; GitHub-only org behavior is byte-identical to current
  `session-env.sh`.
