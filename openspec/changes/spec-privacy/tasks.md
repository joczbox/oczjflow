<!--
  [P] marks tasks eligible for parallel execution. Add [P] only when a task
  touches different files from other [P] tasks in the group, has no dependency
  on prior tasks in the group, and can safely execute without ordering
  constraints. Do not add [P] when tasks modify the same file.
-->

## 1. Policy and data model

- [x] 1.1 Add `templates/privacy.example.yml` with the policy schema, placeholders, and comments; include no real values.
- [x] 1.2 Add `oczjflow privacy init [--mode public|private|summary]` that writes `.opencode/privacy.yml` with mode 600 and refuses to overwrite without `--force`.
- [x] 1.3 Add policy loading and validation in `bin/oczjflow`; reject unknown modes, unknown keys, and tracked private paths.
- [x] 1.4 [P] Add `oczjflow privacy status` that reports mode, annex/binding locations, hook state, and advisory state when no policy exists.
- [x] 1.5 [P] Add tests for policy defaults, invalid modes, and the no-policy legacy path in `tests/privacy.sh`.
- [x] 1.6 Validate this change with the OpenSpec CLI when available; record the CLI version and validation result.

## 2. Scanner

- [x] 2.1 Add the scanner dispatch for `--staged`, `--range`, `--history`, `--check`, `--json`, and `--fix`.
- [x] 2.2 Implement credential rules: token prefixes, private-key blocks, kubeconfig credential fields, bearer headers.
- [x] 2.3 [P] Implement topology rules: RFC 1918 addresses, loopback-with-port, configured internal suffixes, cluster-context patterns.
- [x] 2.4 [P] Implement path rules: home directories, configured source root, worktree roots, rendered artifacts.
- [x] 2.5 [P] Implement identity rules: configured organization names, repository URLs, usernames, emails, cluster names.
- [x] 2.6 [P] Implement artifact rules: bindings, `.env`, kubeconfigs, rendered specs, provenance manifests, private annex paths.
- [x] 2.7 Implement allowlist handling and placeholder recognition; reject a global disable.
- [x] 2.8 Implement redacted text/JSON output and non-zero `--check` behavior.
- [x] 2.9 Implement `--fix` with a private mapping; refuse to rewrite secrets.
- [x] 2.10 [P] Add scanner fixtures for every rule class and an allowlisted example.

## 3. Hooks and CI

- [x] 3.1 Add `oczjflow privacy install-hook` that writes executable `pre-commit` and `commit-msg` hooks idempotently.
- [x] 3.2 Add hook templates that call `oczjflow privacy scan --staged --check` and the message scan.
- [x] 3.3 [P] Add hook tests: install twice, block a staged finding, block a message finding, allow a clean commit.
- [x] 3.4 [P] Document and test the CI range check `oczjflow privacy scan --range <base>..HEAD --check` for `--no-verify` bypasses.

## 4. Private annex and bindings

- [x] 4.1 Implement annex path resolution: `OCZJFLOW_PRIVATE_SPECS`, policy `private_specs`, then `.opencode/private-specs`; reject tracked paths.
- [x] 4.2 Add `oczjflow spec bind <spec-id> [--env <name>]` to create or update a private binding.
- [x] 4.3 Define and validate the binding schema; reject unknown keys, control characters, kubeconfigs, and secrets.
- [x] 4.4 [P] Add public `binding.example.yaml` generation/validation for every placeholder.
- [x] 4.5 [P] Add a private provenance manifest mapping public spec revisions to binding revisions.
- [x] 4.6 [P] Add tests proving no submodule is created and a tracked annex path is rejected.

## 5. Rendering and environments

- [x] 5.1 Add `oczjflow spec render <spec-id> [--env <name>]` with selection order `--env`, `OCZJFLOW_ENV`, `dev`.
- [x] 5.2 Implement `${NAME}` substitution and fail on unresolved placeholders, unknown keys, and control characters.
- [x] 5.3 Write rendered output under `.opencode/tmp` at mode 600 and verify it is ignored.
- [x] 5.4 [P] Support kube profile references in bindings and reject kubeconfig or credential content.
- [x] 5.5 [P] Add tests for default/explicit environments, missing bindings, unresolved placeholders, and tracked rendered output.

## 6. Publication and provenance

- [x] 6.1 Add `oczjflow spec publish <spec-id> [--mode <mode>]` for `public`, `private`, and `summary`.
- [x] 6.2 Enforce public artifact sanitization and stable spec IDs; refuse unallowlisted values.
- [x] 6.3 [P] Add summary generation under `docs/specs/` for `summary` mode.
- [x] 6.4 [P] Document later publication: current-spec publication with a history digest or sanitized history import.
- [x] 6.5 [P] Document SpecKit/OpenSpec render-and-publish integration; keep rendered copies local.
- [x] 6.6 [P] Add tests for each publication mode and for a refused private value.

## 7. History sanitization

- [x] 7.1 Add `oczjflow privacy backup --out <path>` that creates and verifies a `--all` bundle outside the repository.
- [x] 7.2 Refuse any rewrite without a verified bundle and recorded pre-rewrite refs.
- [x] 7.3 Add `oczjflow privacy rewrite --mapping <file> --bundle <file> [--dry-run]` operating on a fresh mirror.
- [x] 7.4 Implement dry-run output with redaction and mapping validation; refuse secret mappings.
- [x] 7.5 Implement post-rewrite verification over every commit and the test suite.
- [x] 7.6 Add force-push guidance with `--force-with-lease`, tags, remote HEAD, and fork/mirror warnings.
- [x] 7.7 [P] Add fixture-repository tests for missing backup, corrupt bundle, dry-run, residual finding, and clean history.

## 8. Documentation and templates

- [x] 8.1 Update `README.md` with policy modes, private annex, bindings, render/publish, hooks, and migration.
- [x] 8.2 [P] Update `templates/AGENTS.md.tmpl` with a concise privacy section and no private examples.
- [x] 8.3 [P] Document the no-submodule decision and the local-clone alternative.
- [x] 8.4 [P] Document the history rewrite checklist and the requirement for a verified bundle.
- [x] 8.5 [P] Add a public `docs/specs/` convention for summary mode.

## 9. Tests and regression

- [x] 9.1 Create `tests/privacy.sh` with isolated fixtures and fake values only.
- [x] 9.2 Cover every requirement ID with at least one positive or negative assertion.
- [x] 9.3 Verify scanner output never prints a secret value in text or JSON.
- [x] 9.4 Run `bash tests/render.sh` and the new privacy suite together; keep the existing 89 assertions green.
- [x] 9.5 Verify hooks run without network access and remain fast for staged scans.

## 10. Repository migration and dogfood

- [x] 10.1 Scan the current tree and history; classify and allowlist only public examples.
- [x] 10.2 Create `.opencode/privacy.yml` with `spec_publication: public` after review.
- [x] 10.3 Install the pre-commit and commit-msg hooks in this clone.
- [x] 10.4 Add the CI range check to the project workflow.
- [x] 10.5 If history rewrite is desired, create and verify the pre-rewrite bundle first, then run a dry-run mapping review.
- [x] 10.6 Record the migration result in `privacy status` and the change's completion notes.

> Migration note: the verified pre-rewrite bundle and dry-run mapping review
> were performed. The destructive history rewrite was intentionally deferred
> pending review; the operation remains documented and tested.
