## Context

oczjflow currently renders `AGENTS.md`, manages zellij sessions, pins kube
contexts, and stages plans before promoting them into SpecKit. Public projects
need specifications that contain enough structure for an agent to execute, but
must not publish personal identifiers, local topology, or binding values. The
existing workflow has no policy, scanner, or publication boundary; sanitization
is manual and usually happens after implementation, when the same values may
already exist in code, tests, commits, or CI output.

Two tempting shortcuts are rejected:

- a worktree of the public repository shares `.git` and remotes, so it is not a
  privacy boundary;
- a submodule publishes the private URL and a commit pointer and leaves public
  clones with a broken dependency.

The feature therefore separates **specification** (public behavior and
decisions) from **binding** (private execution values) and makes publication a
policy decision per project.

## Goals / Non-Goals

### Goals

- Provide a per-project policy with `public`, `private`, and `summary` spec
  publication modes.
- Keep concrete environment values in a private annex and render them only in
  local, disposable artifacts.
- Make pre-commit and commit-msg enforcement the default once a policy exists.
- Preserve public spec history as the canonical record when a project chooses
  public publication.
- Support multiple environments without duplicating public specs.
- Provide a safe, bundle-backed history rewrite workflow.
- Keep existing commands, layouts, and tests working when no policy exists.

### Non-Goals

- Building a secret manager or replacing a vault.
- Storing secrets in bindings or specs.
- Rewriting public history automatically without an operator decision.
- Supporting private annexes through git submodules.
- Guaranteeing removal from forks, mirrors, or host caches after a rewrite.
- Implementing a GUI; all commands remain CLI.

## Decisions

### 1. Public spec, private binding

A public spec uses documented placeholders:

```markdown
Deploy to `${KUBE_PROFILE}` in namespace `${NAMESPACE}`.
```

The private binding supplies values:

```yaml
KUBE_PROFILE: okd
NAMESPACE: example-prod
```

The public spec remains useful for contributors; the binding is required only
to execute in a particular environment. This avoids dual specs and keeps the
public history meaningful.

### 2. No submodule for the private annex

The annex is a separate git clone referenced by local configuration
(`OCZJFLOW_PRIVATE_SPECS`, `.opencode/privacy.yml`, or a documented default
under `.opencode/private-specs`). It is never a gitlink. The public repository
must not contain a `.gitmodules` entry or commit pointer for it.

If an operator wants a pin between a public spec and a private binding, the
private annex stores a provenance manifest; the public repository stores only
the stable spec ID.

### 3. Per-project policy, opt-in enforcement

The policy lives at `<org-root>/.opencode/privacy.yml` and is never committed.
`templates/privacy.example.yml` documents the schema with placeholders. Without
a policy, current behavior is preserved and status output is advisory.

New projects default to `private`; an existing project that publishes specs
selects `public` after scanning and reviewing its current tree.

### 4. Pre-commit, commit-msg, and CI

`oczjflow privacy install-hook` installs both hooks idempotently. The
`pre-commit` hook runs the staged check and fails closed; the `commit-msg` hook
scans the message. CI runs the same scanner over the pushed range so a
`--no-verify` bypass is still caught.

### 5. Scanner is policy-driven and redacts values

The built-in scanner covers secrets, topology, local paths, identity, and
artifact classes. Rules are configurable, but there is no global disable.
Check-only is the default; `--fix` requires a mapping and refuses secrets.
Output never prints a matched secret; JSON includes a redaction marker.

#### Scanner rule classes

- credential material: token prefixes, private-key blocks, kubeconfig
  credential fields, bearer headers
- network topology: RFC 1918 addresses, loopback-with-port, configured
  internal domain suffixes, cluster-context patterns
- local filesystem: home directories, the configured source root, worktree
  roots, rendered artifact paths
- identity: organization names, repository URLs, usernames, email addresses,
  cluster names and contexts
- artifacts: binding directories, `.env` files, kubeconfigs, rendered specs,
  provenance manifests, private annex paths

### 6. Bindings are per spec and environment

The private annex layout is:

```text
bindings/<project>/<spec-id>/<environment>.yaml
```

Selection order is `--env`, `OCZJFLOW_ENV`, then `dev`. Rendering writes
`.opencode/tmp/<spec-id>-<environment>.md` at mode 600. Missing bindings,
unknown keys, unresolved placeholders, and control characters are errors.

### 7. Public history is canonical only when selected

If a project selects `public` before its first published spec, the public spec
history is canonical and sanitized from the start. If a project starts private,
it either publishes current specs with a history digest or imports a sanitized
history produced from a private mirror. Private commit hashes, URLs, and paths
are never published.

### 8. Provenance stays private

A private `provenance.yaml` maps public spec revisions to private binding
revisions. Public code and specs reference the stable spec ID only.

### 9. History rewrite is deliberate and backed up

A rewrite requires a verified `git bundle create --all` backup outside the
repository, runs on a fresh mirror with a private mapping, verifies every
commit, and publishes with `--force-with-lease` plus a fork/mirror warning.

### 10. Kubernetes bindings reference profiles

A binding names a kube profile (`okd`, `kind`) or a logical environment; it
never stores a kubeconfig, token, client key, or raw admin context. The
existing pinned-kubeconfig contract supplies the concrete context.

## Data Model

### Local policy

```yaml
# .opencode/privacy.yml  (local, never committed)
spec_publication: public          # public | private | summary
private_specs: /path/to/private-specs
default_environment: dev
deny:
  - '<configured-internal-domain>'
  - '<configured-organization-name>'
allow:
  - 'example\.(com|org|test)'
```

`templates/privacy.example.yml` contains the same keys with placeholders and
comments.

### Public spec

```text
specs/<spec-id>/
├── spec.md
├── plan.md
├── tasks.md
└── binding.example.yaml
```

### Private annex

```text
private-specs/
├── projects/<project>/bindings/<spec-id>/<environment>.yaml
├── projects/<project>/provenance.yaml
└── specs/<spec-id>/...            # when spec_publication is private
```

### Rendered artifact

```text
.opencode/tmp/<spec-id>-<environment>.md   # mode 600, ignored
```

## Command Surface

```text
oczjflow privacy init [--mode public|private|summary]
oczjflow privacy scan [--staged|--range <r>|--history] [--check] [--json] [--fix]
oczjflow privacy status
oczjflow privacy install-hook
oczjflow privacy backup [--out <path>]
oczjflow privacy rewrite --mapping <file> --bundle <file> [--dry-run]

oczjflow spec bind <spec-id> [--env <name>]
oczjflow spec render <spec-id> [--env <name>]
oczjflow spec publish <spec-id> [--mode <mode>]
```

All commands that can print a finding MUST redact secrets. All commands that
write local artifacts MUST use restrictive modes and `mktemp` for temporary
files.

## Risks / Trade-offs

- **False negatives**: a scanner is not a proof. Hooks, CI, human review, and a
  conservative allowlist are layered.
- **Hook bypass**: `--no-verify` is possible; the range check in CI is the
  backstop.
- **Binding drift**: a binding can become stale or reference a removed
  placeholder; validation runs on every render and publication.
- **Public context loss**: a private project that publishes later needs an
  explicit digest or sanitized history import.
- **History rewrite**: forks/mirrors may retain old objects; publication must
  warn and coordinate.
- **Tool compatibility**: SpecKit/OpenSpec expect concrete plans; the render
  step bridges this but must be documented and tested.
- **Performance**: history scanning can be slow; staged scanning must remain
  fast enough for a pre-commit hook.

## Migration

1. Run `oczjflow privacy init --mode <mode>`.
2. Scan the current tree and history; fix or allowlist findings.
3. For public projects, review the existing specs and select `public`.
4. Move concrete values into the private annex; add placeholders and
   `binding.example.yaml` to public specs.
5. Install hooks and add the CI range check.
6. Optionally run the bundle-backed history rewrite after a verified backup.

No repository is required to adopt the feature immediately; the default
behavior without a policy is unchanged.
