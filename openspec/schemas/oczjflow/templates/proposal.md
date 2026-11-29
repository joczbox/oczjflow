## Why

<!-- Motivation for this change. -->

## What Changes

<!-- Specific changes being proposed. -->

## Capabilities

### New Capabilities

- `<name>`: <description>

### Modified Capabilities

- `<existing-name>`: <what changes>

### Removed Capabilities

- `<name>`: <reason for removal>

## Data Classification

Identify the kinds of data this change handles:

- **Public**: behavior, decisions, public identifiers, example values.
- **Binding**: environment-specific values needed to execute (hosts, paths,
  namespaces, profiles, organization names).
- **Secret**: credentials, keys, certificates, tokens. Never stored in a spec
  or a binding; reference a secret store.

## Impact

<!-- Affected files, commands, behaviors, and migrations. -->

## Constitution Alignment

Assessed against the oczjflow constitution in
`.specify/memory/constitution.md`.

### I. Bash-Only, Dependency-Light

**Assessment**: PASS | N/A

<!-- Does the change remain implementable in bash plus existing tools? -->

### II. Additive Compatibility

**Assessment**: PASS | N/A

<!-- Does the change preserve existing layouts and opt-in behavior? -->

### III. Local Artifacts, Committed Contracts

**Assessment**: PASS | N/A

<!-- Are private values local while public artifacts remain self-contained? -->

### IV. Verify With Fixtures

**Assessment**: PASS | N/A

<!-- Are tests isolated from real credentials and real environments? -->

### V. Token and Secret Isolation

**Assessment**: PASS | N/A

<!-- Are secrets kept out of specs, bindings, output, and history? -->
