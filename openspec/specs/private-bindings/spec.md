# private-bindings Specification

## Purpose

Keep environment-specific execution values in a separate private annex, with
per-spec and per-environment bindings and local rendering, without using git
submodules.

## Requirements

### Requirement: PRIV-010 — Private annex is a separate clone

A private annex MUST be a separate git repository cloned to a local path.
oczjflow MUST NOT require, create, or recommend a git submodule for private
data. The public repository MUST NOT contain a `.gitmodules` entry or gitlink
that references the private annex.

#### Scenario: No submodule is created
- **GIVEN** a project that enables private bindings
- **WHEN** the user runs `oczjflow privacy init`
- **THEN** no `.gitmodules` entry is created
- **AND** no gitlink is staged

#### Scenario: Existing private submodule is rejected
- **GIVEN** a repository with a `.gitmodules` URL that is not allowlisted as
  public
- **WHEN** the scanner runs over staged changes
- **THEN** it reports a private-reference finding and blocks the commit

### Requirement: PRIV-011 — Local annex configuration

The private annex location MUST be configured locally, not committed. The
supported sources are, in order:

1. `OCZJFLOW_PRIVATE_SPECS`
2. `private_specs` in `.opencode/privacy.yml`
3. a documented default under `.opencode/private-specs`

The path MUST be outside tracked directories or inside an ignored
`.opencode/` directory. `oczjflow privacy status` MUST warn when the configured
path is tracked.

#### Scenario: Environment override wins
- **GIVEN** both an environment variable and a policy path
- **WHEN** the render command resolves the annex
- **THEN** the environment variable is used

#### Scenario: Tracked annex path is rejected
- **GIVEN** `private_specs` points at `specs/private`
- **WHEN** the policy is loaded
- **THEN** validation fails and explains that the path must be local or ignored

### Requirement: PRIV-012 — Per-spec, per-environment binding layout

Bindings MUST be stored in the private annex using a stable layout:

```text
bindings/<project>/<spec-id>/<environment>.yaml
```

The default environment MUST be `dev`. Environment selection MUST use
`--env <name>` first, then `OCZJFLOW_ENV`, then `dev`. Environment names MUST
match `[a-z0-9][a-z0-9_-]*`.

#### Scenario: Default environment
- **GIVEN** no `--env` and no `OCZJFLOW_ENV`
- **WHEN** a spec is rendered
- **THEN** `bindings/<project>/<spec-id>/dev.yaml` is used

#### Scenario: Explicit environment
- **GIVEN** `bindings/<project>/<spec-id>/stage.yaml` exists
- **WHEN** the user runs `oczjflow spec render <spec-id> --env stage`
- **THEN** the stage binding is used

#### Scenario: Missing environment fails
- **GIVEN** no binding for `prod`
- **WHEN** the user renders with `--env prod`
- **THEN** the command fails with the expected path and does not fall back to
  another environment

### Requirement: PRIV-013 — Public binding example

A public spec directory MUST include a `binding.example.yaml` when the spec
uses placeholders. The example MUST list required keys and safe example values
such as `example.com`, `example-prod`, or `example-org`. It MUST NOT contain a
real path, host, organization, cluster context, or credential.

#### Scenario: Example documents required keys
- **GIVEN** a public spec using `${REGISTRY}` and `${NAMESPACE}`
- **WHEN** a contributor reads `binding.example.yaml`
- **THEN** both keys are documented with non-sensitive example values

#### Scenario: Example validation
- **GIVEN** a public spec placeholder with no corresponding binding example key
- **WHEN** publication validation runs
- **THEN** it reports the missing key and refuses to publish

### Requirement: PRIV-014 — Bindings are rendered, never committed

`oczjflow spec render <spec-id>` MUST write the rendered specification to
`.opencode/tmp/<spec-id>-<environment>.md` with mode 600. The rendered file
MUST be ignored by git and MUST NOT be referenced by a committed artifact.

#### Scenario: Rendered file is local
- **GIVEN** a successful render
- **WHEN** the user checks git status
- **THEN** the rendered file does not appear
- **AND** its mode is 600

#### Scenario: Rendered file is staged
- **GIVEN** a rendered file under `.opencode/tmp`
- **WHEN** a forced `git add` stages it
- **THEN** the pre-commit scan blocks the commit

### Requirement: PRIV-015 — Placeholder resolution and failure

The renderer MUST substitute `${NAME}` placeholders from the selected binding.
It MUST fail when a placeholder has no binding value, when a binding contains
an unknown key, or when a value contains a control character or newline.
Failure MUST identify the spec and placeholder, never the value.

#### Scenario: Unresolved placeholder fails
- **GIVEN** a public spec with `${REGISTRY}` and a binding without `REGISTRY`
- **WHEN** render runs
- **THEN** it exits non-zero and names `REGISTRY`

#### Scenario: Unknown binding key fails
- **GIVEN** a binding key not referenced by the spec
- **WHEN** validation runs
- **THEN** it reports the unused key and fails

### Requirement: PRIV-016 — Kubernetes bindings reference profiles

A kube-related binding MUST reference a profile name (`kube_profile: okd`) or a
logical environment name. It MUST NOT contain a kubeconfig, token, client
certificate/key data, or a raw cluster-admin context.

#### Scenario: Kube profile reference
- **GIVEN** a binding with `KUBE_PROFILE: okd`
- **WHEN** the rendered spec is executed in a tab
- **THEN** the existing pinned kubeconfig for `okd` is selected

#### Scenario: Kube credential rejected
- **GIVEN** a binding containing `client-key-data`
- **WHEN** the scanner examines it
- **THEN** it reports a secret finding and blocks publication
