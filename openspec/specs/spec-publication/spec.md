# spec-publication Specification

## Purpose

Publish sanitized specifications or summaries according to the selected mode,
preserve stable IDs and private provenance, and support later public-history
publication.

## Requirements

### Requirement: PRIV-030 — Publication modes and artifacts

The publication behavior MUST follow the policy mode:

- `public`: sanitized `specs/<id>/` artifacts are committed; the public spec
  history is canonical; only bindings remain private.
- `private`: no `specs/` artifacts are committed; the private annex is
  canonical; a sanitized `docs/specs/` summary MAY be committed.
- `summary`: `docs/specs/<id>.md` summaries are committed; full specs and
  bindings remain private.

#### Scenario: Public artifacts
- **GIVEN** `spec_publication: public`
- **WHEN** a spec is published
- **THEN** `specs/<id>/spec.md`, `plan.md`, `tasks.md`, and
  `binding.example.yaml` are present and sanitized

#### Scenario: Private artifacts
- **GIVEN** `spec_publication: private`
- **WHEN** a spec is published
- **THEN** no `specs/` file is added
- **AND** a summary may be added under `docs/specs/`

#### Scenario: Summary artifacts
- **GIVEN** `spec_publication: summary`
- **WHEN** a spec is published
- **THEN** only `docs/specs/<id>.md` is added

### Requirement: PRIV-031 — Canonical public history

When a project selects `public` before its first published spec, the public
spec history MUST be canonical and sanitized from the first commit. The project
MUST NOT need a later history rewrite to publish subsequent specs.

#### Scenario: First public spec
- **GIVEN** a project with `spec_publication: public` and no prior specs
- **WHEN** the first spec is committed
- **THEN** the public history contains the spec with placeholders only

#### Scenario: Later spec retains context
- **GIVEN** an existing public spec history
- **WHEN** a later spec is added
- **THEN** the public history shows the prior decisions and the new spec
- **AND** no private binding value is present

### Requirement: PRIV-032 — Later publication and history import

A project that starts `private` or `summary` and later selects `public` MUST
choose one documented path:

1. publish current specs with a public history digest, or
2. import a sanitized spec history created from a private mirror.

The import MUST use a sanitized mapping, MUST NOT publish private commit
hashes, repository URLs, or paths, and MUST preserve stable spec IDs.

#### Scenario: Publish current specs only
- **GIVEN** a private spec history
- **WHEN** the project selects `public` and publishes current specs
- **THEN** public history begins at publication and a digest summarizes prior
  private decisions

#### Scenario: Sanitized history import
- **GIVEN** a private mirror and a mapping
- **WHEN** the import runs
- **THEN** only sanitized commits are added to public history
- **AND** no private hash or URL appears in the public graph

### Requirement: PRIV-033 — Stable IDs and provenance

Every spec MUST have a stable ID shared by public artifacts, private bindings,
and code references. The private annex MUST contain a provenance manifest that
maps public spec revisions to private binding revisions. The manifest MUST be
local and MUST NOT be committed to the public repository.

#### Scenario: Stable ID across artifacts
- **GIVEN** spec `002-deploy`
- **WHEN** public spec, binding, and code references are inspected
- **THEN** all use the same ID
- **AND** the private manifest maps the public revision to the binding revision

#### Scenario: Provenance is not public
- **GIVEN** a private manifest
- **WHEN** the public tree is inspected
- **THEN** no manifest path or content is present

### Requirement: PRIV-034 — Public artifact sanitization

A public spec, plan, task list, summary, or generated AGENTS.md section MUST
NOT contain:

- private paths, repository URLs, or organization names
- hostnames, IP addresses, cluster contexts, or namespaces not on the public
  allowlist
- credentials, kubeconfigs, or binding values
- rendered output from a private binding

Public artifacts MUST use documented placeholders and reference
`binding.example.yaml`.

#### Scenario: Publication refuses a private value
- **GIVEN** a public spec with an unallowlisted private host
- **WHEN** `oczjflow spec publish` runs
- **THEN** it exits non-zero and names the rule and line

#### Scenario: Placeholder-only publication succeeds
- **GIVEN** a spec using allowlisted placeholders
- **WHEN** publication runs
- **THEN** the public artifacts are written

### Requirement: PRIV-035 — Specification-tool integration

The workflow MUST document how SpecKit and OpenSpec run against a rendered
specification while publishing only sanitized artifacts. A rendered spec MUST
live under `.opencode/tmp`, MUST be mode 600, and MUST NOT be committed. Public
`plan.md`, `tasks.md`, and OpenSpec deltas MUST remain placeholder-based.

#### Scenario: SpecKit plan uses a rendered spec
- **GIVEN** a private binding and a public spec
- **WHEN** the user renders and runs the planning workflow
- **THEN** the plan is created from the rendered copy
- **AND** only the sanitized plan is committed

#### Scenario: OpenSpec delta remains sanitized
- **GIVEN** an OpenSpec change with placeholders
- **WHEN** the change is committed
- **THEN** no binding value or private path is present
