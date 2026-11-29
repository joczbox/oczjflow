## ADDED Requirements

### Requirement: PRIV-020 — Scanner scopes

`oczjflow privacy scan` MUST support:

- `--staged`: scan content staged for the next commit
- `--range <rev-range>`: scan every commit in the range
- `--history`: scan all reachable commits
- `--check`: non-zero exit on any finding, for CI
- `--fix`: opt-in replacement using a private mapping
- `--json`: machine-readable output

With no scope, the command MUST scan the working tree's tracked files and
report advisory findings.

#### Scenario: Staged scope
- **GIVEN** a staged file with a private address
- **WHEN** `oczjflow privacy scan --staged --check` runs
- **THEN** it exits non-zero and reports the file and line

#### Scenario: Range scope catches bypassed hooks
- **GIVEN** a commit created with `--no-verify` that contains a secret
- **WHEN** `oczjflow privacy scan --range origin/main..HEAD --check` runs
- **THEN** it exits non-zero and identifies the commit

#### Scenario: History scope
- **GIVEN** a repository whose current tree is clean but whose history contains
  a private path
- **WHEN** `oczjflow privacy scan --history` runs
- **THEN** it reports the affected commits without printing secret values

### Requirement: PRIV-021 — Rule classes

The scanner MUST implement rules for at least:

- credential material: known token prefixes, private-key blocks, kubeconfig
  credential fields, bearer headers
- network topology: RFC 1918 addresses, loopback addresses with ports,
  configured internal domain suffixes
- local filesystem: home directories, the configured source root, worktree
  roots, rendered artifact paths
- identity: configured organization names, repository URLs, usernames, email
  addresses, cluster names and contexts
- artifacts: binding directories, `.env` files, kubeconfigs, rendered specs,
  provenance manifests, private annex paths

Rules MUST be configurable in the local policy. The default rules MUST be
safe for a public repository.

#### Scenario: Private address
- **GIVEN** a staged spec containing an RFC 1918 address
- **WHEN** the scanner runs
- **THEN** it reports a topology finding

#### Scenario: Configured organization name
- **GIVEN** a policy deny entry for an organization name
- **WHEN** a staged file contains that name
- **THEN** it reports an identity finding

#### Scenario: Public example is allowed
- **GIVEN** a staged spec containing `example.com`
- **WHEN** the default allowlist is active
- **THEN** no finding is reported

### Requirement: PRIV-022 — Allowlist and placeholders

The policy MUST support an allowlist for public example values, test fixtures,
and documented placeholders. A finding MUST be suppressible only by an explicit
allow entry or a documented placeholder; a blanket "ignore everything" switch
MUST NOT exist.

#### Scenario: Fixture allowlist
- **GIVEN** an allow entry for `tests/fixtures/**`
- **WHEN** a fixture contains a fake address
- **THEN** the scan permits it and records the allow rule

#### Scenario: No global disable
- **GIVEN** a policy that attempts to disable all rules
- **WHEN** the policy is validated
- **THEN** validation fails

### Requirement: PRIV-023 — Redaction

Scanner output MUST identify the rule, file, and line. It MUST redact the
matched secret value. JSON output MUST NOT contain the full secret. `--fix` MUST
use the mapping only for non-secret values and MUST refuse to rewrite a secret.

#### Scenario: Secret is redacted
- **GIVEN** a staged token
- **WHEN** the scanner reports the finding
- **THEN** the output contains a redaction marker and not the token

#### Scenario: Fix refuses a secret
- **GIVEN** a finding classified as secret
- **WHEN** the user runs `--fix`
- **THEN** the command refuses to modify the file and exits non-zero

### Requirement: PRIV-024 — Pre-commit and commit-msg hooks

`oczjflow privacy install-hook` MUST install executable `pre-commit` and
`commit-msg` hooks in the current clone's `.git/hooks`, idempotently. The
`pre-commit` hook MUST run the staged check and fail closed. The `commit-msg`
hook MUST scan the message for the same identity and topology rules. Hooks MUST
not require network access.

#### Scenario: Hook installation is idempotent
- **GIVEN** no hooks installed
- **WHEN** `oczjflow privacy install-hook` runs twice
- **THEN** the second run reports that the hooks are current
- **AND** each hook exists exactly once

#### Scenario: Commit is blocked
- **GIVEN** an installed hook and a staged private path
- **WHEN** the user commits
- **THEN** the commit is rejected with a finding and remediation hint

#### Scenario: Commit message is blocked
- **GIVEN** an installed `commit-msg` hook and a message naming a private
  organization
- **WHEN** the user commits
- **THEN** the commit is rejected

### Requirement: PRIV-025 — CI backstop

The repository MUST document a CI check equivalent to
`oczjflow privacy scan --range <base>..HEAD --check`. The check MUST run even
when local hooks are bypassed. It MUST fail on secrets and on policy violations
for the configured publication mode.

#### Scenario: Bypassed hook is caught
- **GIVEN** a commit created with `--no-verify`
- **WHEN** CI runs the range check
- **THEN** the job fails

### Requirement: PRIV-026 — Status and scan records

`oczjflow privacy status` MUST summarize policy mode, annex and binding paths,
hook state, unresolved placeholders, and the most recent scan result. It MUST
NOT print secret values. If no scan has run, it MUST say so.

#### Scenario: Status after a clean scan
- **GIVEN** a successful staged scan
- **WHEN** `oczjflow privacy status` runs
- **THEN** it reports the clean result and the time of the scan

#### Scenario: Status never leaks
- **GIVEN** a finding classified as secret
- **WHEN** status prints the last scan
- **THEN** the value remains redacted
