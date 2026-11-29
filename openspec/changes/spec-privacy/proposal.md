## Why

oczjflow is used to create and work on publicly accessible open source
projects. Specifications and plans need concrete execution details—hosts,
paths, cluster contexts, namespaces, registries, organization names—but public
repositories must not carry personal identifiers or local network
configuration. Today the workflow has no policy, scanner, or publication
boundary. Sanitization is ad hoc and typically happens late, after
implementation, when the same values may already exist in code, tests,
fixtures, commit messages, branch names, or CI output.

Two common workarounds are unsafe or expensive:

- A **git worktree** of the public repository is not a privacy boundary. It
  shares `.git`, refs, and remotes; a private branch can be pushed by mistake.
- A **git submodule** pointing at a private annex publishes the private
  repository URL and a commit pointer in `.gitmodules`, and leaves public
  clones with a broken dependency.

At the same time, specification history is valuable. Some projects want specs
public as a record of features considered and implemented; others do not. A
single global rule cannot serve both, and an unsanitized history is useful for
building context for later specifications only when it stays private or is
published deliberately in sanitized form.

## What Changes

- Add a per-project privacy policy with three spec publication modes:
  `public`, `private`, and `summary`.
- Split public specifications from private environment bindings. Public specs
  use placeholders; private bindings hold concrete values per environment.
- Add a private annex convention based on a separate private clone referenced
  by local configuration. Do not use a git submodule for private data.
- Add `oczjflow privacy scan`, `oczjflow privacy status`, and
  `oczjflow privacy install-hook`. Install `pre-commit` and `commit-msg` hooks
  that fail closed; add a CI backstop for `--no-verify` bypasses.
- Add `oczjflow spec bind`, `oczjflow spec render`, and
  `oczjflow spec publish` for binding management, multi-environment rendering,
  and sanitized publication.
- Add stable spec IDs and a private provenance manifest that maps public spec
  revisions to private binding revisions without exposing private paths or
  commit hashes in the public repository.
- Add a history sanitization workflow that requires a verified
  `git bundle create --all` backup, rewrites on a mirror with an explicit
  mapping, verifies every commit, and force-pushes with coordination.
- Document the policy, conventions, and migration in `README.md` and the
  generated `AGENTS.md` template.
- Add fixtures for fake PII, secrets, local paths, bindings, and multi-
  environment rendering. Never use real environment values in tests.

## Capabilities

### New Capabilities

- `privacy-policy`: Data classification and per-project specification
  publication modes, with opt-in enforcement and backward-compatible defaults.
- `private-bindings`: Private annex layout, per-environment bindings, kube
  profile references, rendering, and path guards.
- `privacy-scanning`: Staged, range, and history scanning; rule classes;
  redaction; pre-commit and commit-msg hooks; CI backstop; status reporting.
- `spec-publication`: Public, private, and summary artifacts; stable IDs;
  provenance; canonical public history and later publication.
- `history-sanitization`: Bundle-backed history rewrite, verification, and
  coordinated force-push.

### Modified Capabilities

- None. The change is additive; a repository that does not create a policy
  keeps its current behavior and gains only advisory status output.

### Removed Capabilities

- None.

## Data Classification

This change distinguishes three classes:

- **Public**: behavior, requirements, decisions, architecture, public package
  names, public URLs, and documented example values such as `example.com`.
- **Binding**: environment-specific values required to execute a spec, such as
  hostnames, local paths, namespaces, registries, organization names, kube
  profile names, and cluster context names. These live in the private annex,
  never in a public spec.
- **Secret**: tokens, private keys, certificates, pull secrets, and passwords.
  These never live in a spec or a binding; a binding may reference a secret
  name or a secret store path, never the value.

## Impact

### Files and interfaces

- `bin/oczjflow`: `privacy` and `spec` subcommands, policy loading, scanner,
  hook installation, rendering, publication, provenance, and rewrite support.
- `templates/privacy.example.yml`: committed, sanitized policy schema with
  placeholders only.
- `templates/AGENTS.md.tmpl`: documentation of the policy, private annex, and
  publication modes.
- `tests/render.sh` or a new `tests/privacy.sh`: fake-data fixtures for every
  rule class and publication mode.
- `README.md`: operator documentation and migration guidance.
- `openspec/schemas/oczjflow/`: this project's OpenSpec schema and templates.
- `openspec/changes/spec-privacy/`: this change.

### Behavior

- No policy file: advisory only; current behavior, commands, and layouts are
  unchanged.
- Policy present: scanner and hooks enforce the configured publication mode
  and block secrets or binding files from public commits.
- Private annex: local only, outside tracked paths; no `.gitmodules` entry and
  no public gitlink.
- Public specs: sanitized placeholders; stable IDs; no private paths, URLs,
  cluster contexts, organization names, or credentials.
- History: public history is canonical only when the project selects `public`;
  otherwise the private repository is canonical and publication is explicit.

### Migration

- Existing repositories run `oczjflow privacy init --mode <mode>` to create a
  local policy; `public` preserves the current public-spec behavior after a
  review, while new or sensitive projects default to `private`.
- Existing public specs are scanned; findings are fixed or allowlisted before
  enforcement is enabled.
- A repository that later chooses `public` either publishes current specs with
  a history digest or imports a sanitized spec history; private commit hashes
  and URLs are never published.
- History rewrite is optional and requires a verified bundle backup first.

### Tests

- Scanner: secrets, private IPs, local paths, internal domains, cluster
  contexts, organization names, and binding files are detected without
  printing the matched secret.
- Hooks: staged commits are blocked; allowlisted examples pass; `--no-verify`
  bypasses are caught by the range check.
- Bindings: per-environment selection; unresolved placeholders fail; private
  paths cannot be committed.
- Publication: public, private, and summary modes produce the expected files.
- Rewrite: dry-run and verification operate on fixtures; no real repository is
  rewritten by tests.
- Regression: the existing render/init/status test suite remains green.

## Constitution Alignment

Assessed against the oczjflow constitution in
`.specify/memory/constitution.md`.

### I. Bash-Only, Dependency-Light

**Assessment**: PASS

The scanner, policy loader, hook installer, renderer, and publication helpers
remain bash with coreutils, `git`, `awk`, and `jq`. External secret scanners
are optional accelerators; the built-in rules work without them. No new
runtime service is required.

### II. Additive Compatibility

**Assessment**: PASS

Enforcement is opt-in. Without a policy file, existing commands and layout are
unchanged and privacy output is advisory. New subcommands are additive; the
existing plan, kube, and render contracts are not modified.

### III. Local Artifacts, Committed Contracts

**Assessment**: PASS

Private bindings, the private annex, rendered specs, and provenance manifests
are local. Public specs are self-contained, use placeholders, and never depend
on a private path. A private annex is a separate clone, not a public
`.gitmodules` entry.

### IV. Verify With Fixtures

**Assessment**: PASS

Every scanner rule and publication mode is tested with fake values under an
isolated fixture root. No test reads a real kubeconfig, token, cluster, or
private annex. The existing suite remains the regression gate.

### V. Token and Secret Isolation

**Assessment**: PASS

Secrets are never written to specs or bindings. Scanner output reports rule,
file, and line with the matched value redacted. Hooks fail closed, and history
verification scans every commit before publication. Existing token and kube
isolation contracts are unchanged.
