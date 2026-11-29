# history-sanitization Specification

## Purpose

Provide a safe, bundle-backed history rewrite workflow with explicit mapping,
per-commit verification, and coordinated force-push guidance.

## Requirements

### Requirement: PRIV-040 — Backup before rewrite

Before any history rewrite, the operator MUST create a bundle containing every
reference:

```sh
git bundle create <secure-path>/<repo>-pre-rewrite-<date>.bundle --all
```

The bundle MUST be written outside the repository, in a directory with mode
700. The command MUST refuse to proceed when the bundle is missing, empty, or
fails verification.

#### Scenario: Missing backup aborts
- **GIVEN** a rewrite request with no bundle
- **WHEN** the rewrite command runs
- **THEN** it exits non-zero and explains how to create the bundle

#### Scenario: Backup is outside the repository
- **GIVEN** a bundle path inside the working tree
- **WHEN** the command validates the path
- **THEN** it refuses and requires a path outside the repository

### Requirement: PRIV-041 — Bundle verification

The rewrite workflow MUST run `git bundle verify` against the created bundle
and MUST record the bundle path and the pre-rewrite reference hashes. It MUST
verify that the bundle contains the branch or tag being rewritten.

#### Scenario: Verification succeeds
- **GIVEN** a valid `--all` bundle
- **WHEN** verification runs
- **THEN** it reports the contained refs and proceeds

#### Scenario: Corrupt bundle
- **GIVEN** a truncated bundle
- **WHEN** verification runs
- **THEN** it fails and no rewrite occurs

### Requirement: PRIV-042 — Rewrite on a mirror with an explicit mapping

The rewrite MUST run on a fresh mirror clone, not the working clone, using an
explicit private mapping for names, paths, domains, and identities. The mapping
MUST NOT be committed to the public repository. Author and committer identity
changes MUST be opt-in and documented.

#### Scenario: Mirror is used
- **GIVEN** a working clone with uncommitted changes
- **WHEN** the rewrite runs
- **THEN** those changes are not included
- **AND** the rewrite operates on the mirror

#### Scenario: Mapping is private
- **GIVEN** a mapping file
- **WHEN** the public tree is inspected
- **THEN** the mapping is absent

### Requirement: PRIV-043 — Verify every commit

After rewriting, the workflow MUST scan every reachable commit and tree for the
old patterns, MUST report residual findings, and MUST run the project's test
suite. It MUST NOT publish while a secret or policy-blocked finding remains.

#### Scenario: Residual PII blocks publication
- **GIVEN** a rewritten history with one remaining private path
- **WHEN** verification runs
- **THEN** it reports the commit and refuses to publish

#### Scenario: Clean history passes
- **GIVEN** a rewritten history with no findings
- **WHEN** verification and tests run
- **THEN** publication is permitted

### Requirement: PRIV-044 — Coordinated publication

Publishing a rewritten history MUST use `--force-with-lease`, update tags and
the remote default branch deliberately, and document that collaborators and
forks must re-clone. The workflow MUST warn that forks, mirrors, and host
caches may retain old objects.

#### Scenario: Lease-protected push
- **GIVEN** a verified rewrite
- **WHEN** the push runs
- **THEN** it uses `--force-with-lease`
- **AND** it fails if the remote moved unexpectedly

#### Scenario: Fork warning
- **GIVEN** a public repository with forks
- **WHEN** publication is prepared
- **THEN** the output warns that forks may retain the old history

### Requirement: PRIV-045 — Dry-run and redaction

The rewrite workflow MUST support a dry-run that prints the planned
replacements without modifying objects. It MUST redact secret values and MUST
refuse to write a mapping entry for a secret automatically.

#### Scenario: Dry-run is non-destructive
- **GIVEN** a mapping and a mirror
- **WHEN** `--dry-run` runs
- **THEN** no ref or object is changed
- **AND** the planned replacements are listed with redaction

#### Scenario: Secret replacement refused
- **GIVEN** a mapping entry for a token
- **WHEN** the rewrite validates the mapping
- **THEN** it refuses and requires the secret to be rotated and removed
