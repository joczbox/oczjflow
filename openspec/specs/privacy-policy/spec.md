# privacy-policy Specification

## Purpose

Define the local, opt-in privacy policy and the public/private/summary
specification publication modes that determine which artifacts may be
committed.

## Requirements

### Requirement: PRIV-001 — Opt-in policy activation

oczjflow MUST load privacy policy from a local file at
`<org-root>/.opencode/privacy.yml`. The repository MUST also provide a
sanitized `templates/privacy.example.yml` that documents the schema without
containing private values.

If no policy file exists, oczjflow MUST preserve current behavior: no commit is
blocked, no file is moved, and privacy status output is advisory. The tool MUST
NOT create a policy implicitly.

#### Scenario: No policy preserves legacy behavior
- **GIVEN** a repository with no `.opencode/privacy.yml`
- **WHEN** the user runs `oczjflow privacy scan --staged`
- **THEN** the command reports findings as warnings and exits successfully
- **AND** no commit hook is installed automatically

#### Scenario: Policy is local and the example is public
- **GIVEN** a repository with a committed `templates/privacy.example.yml`
- **WHEN** a contributor clones the repository
- **THEN** the example contains only placeholders and documented keys
- **AND** it contains no private paths, organization names, or environment
  values

### Requirement: PRIV-002 — Specification publication modes

The policy MUST support exactly three `spec_publication` modes: `public`,
`private`, and `summary`. The mode MUST be explicit; an unknown or malformed
mode MUST fail validation. Mode behavior is defined by the scenarios below.

#### Scenario: Public mode permits sanitized specs
- **GIVEN** `spec_publication: public`
- **WHEN** a staged `specs/001-example/spec.md` contains only allowlisted
  placeholders
- **THEN** the pre-commit scan permits the commit

#### Scenario: Private mode blocks tracked specs
- **GIVEN** `spec_publication: private`
- **WHEN** a staged change adds `specs/001-example/spec.md`
- **THEN** the scan blocks the commit and reports the policy mode
- **AND** suggests the private annex path

#### Scenario: Summary mode permits only summaries
- **GIVEN** `spec_publication: summary`
- **WHEN** a staged change adds `docs/specs/001-example.md` with sanitized
  behavior and no binding values
- **THEN** the scan permits the commit
- **AND** the same change adding a full `specs/001-example/spec.md` is blocked

#### Scenario: Invalid mode fails validation
- **GIVEN** a policy with `spec_publication: everything`
- **WHEN** any privacy command loads the policy
- **THEN** the command exits non-zero with an actionable validation error

### Requirement: PRIV-003 — Data classification

The policy MUST classify content as `public`, `binding`, or `secret`. The
scanner MUST apply the rule classes in PRIV-021 and MUST treat any credential
value as `secret` regardless of where it appears.

#### Scenario: Binding data is classified separately
- **GIVEN** a public spec that references `${REGISTRY}`
- **WHEN** the private binding defines `REGISTRY: registry.example.com`
- **THEN** the public spec contains only the placeholder
- **AND** the binding is never staged for a public commit

#### Scenario: Secret values are never classified as binding
- **GIVEN** a binding value that looks like a token
- **WHEN** the scanner examines the binding
- **THEN** it reports a secret finding
- **AND** the value is not echoed unredacted

### Requirement: PRIV-004 — Enforcement boundaries

Regardless of publication mode, the scanner MUST block:

- secret-shaped values in any tracked file
- a private annex path inside a tracked directory
- a `.gitmodules` entry that points at a private repository
- a kubeconfig, rendered spec, or provenance manifest staged for commit

#### Scenario: Public mode still blocks a secret
- **GIVEN** `spec_publication: public`
- **WHEN** a staged spec contains a private-key block
- **THEN** the scan blocks the commit

#### Scenario: Private annex path is blocked
- **GIVEN** a private annex at `.opencode/private-specs`
- **WHEN** a staged change attempts to add that path to the index
- **THEN** the scan blocks the commit and explains that the path must remain
  ignored

### Requirement: PRIV-005 — Policy validation and status

`oczjflow privacy status` MUST report:

- whether a policy exists and which publication mode is active
- the configured private annex and binding locations, without revealing
  secret values
- whether `pre-commit` and `commit-msg` hooks are installed
- unresolved binding placeholders for the current spec
- the most recent scan result if one is recorded

#### Scenario: Status is actionable without a policy
- **GIVEN** no policy file
- **WHEN** the user runs `oczjflow privacy status`
- **THEN** it reports that enforcement is inactive
- **AND** suggests `oczjflow privacy init`

#### Scenario: Status reports hook state
- **GIVEN** a policy and a missing `commit-msg` hook
- **WHEN** the user runs `oczjflow privacy status`
- **THEN** it reports the missing hook and the install command
