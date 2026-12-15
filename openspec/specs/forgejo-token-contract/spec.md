# forgejo-token-contract Specification

## Purpose

TBD - created by archiving change 2026-12-15-forgejo-token-contract. Update Purpose after archive.

## Requirements

### Requirement: RFC 2119 interpretation

The key words MUST, SHALL, SHOULD, and MAY in this specification are to be
interpreted as described in RFC 2119. All hostnames, paths, and identities in
this document are placeholders.

#### Scenario: Placeholder discipline
- GIVEN any normative example in this specification
- WHEN the change is scanned for real hostnames, organizations, paths, or
  credentials
- THEN no such material is found

### Requirement: Generalized session env sourcing

The tooling MUST render `session-env.sh` so that it sources every regular
file matching `tmp/*.env` under the org's `.opencode` directory with
`set -a` / `set +a`. `gh.env` SHALL continue to work unchanged.

#### Scenario: GitHub-only org unchanged
- GIVEN an org with no `.oczjflow-forgejo` marker and no `fj.env`
- WHEN the session env is sourced
- THEN `GH_TOKEN` is defined, `GH_CONFIG_DIR` is set, and no forgejo
  artifacts are created or referenced

#### Scenario: Multiple env files
- GIVEN `gh.env` and `fj.env` both present under `.opencode/tmp/`
- WHEN the session env is sourced
- THEN both `GH_TOKEN` and `FJ_TOKEN` are exported to all child processes

#### Scenario: Missing tmp directory
- GIVEN the org root has never run the token scaffold
- WHEN the session env is sourced
- THEN the glob matches nothing and sourcing succeeds silently

### Requirement: Toolkit forgejo credential helper

The toolkit SHALL ship a `fj-git-credential` helper. The helper MUST speak
the git credential protocol on stdin (`protocol=`, `host=`, `path=`) and MUST
print exactly `username=…\npassword=…\n` or exit non-zero with no output. The
helper MUST NOT print the token to stderr, MUST NOT log it, and MUST ignore
unrelated keys in env files.

#### Scenario: Host-scoped selection
- GIVEN a request with `path=owner/repo` and an `fj.env` defining `FJ_TOKEN`
- WHEN the helper runs
- THEN it prints `username=<fj.env's FJ_USER or the default>` and
  `password=<FJ_TOKEN>`

#### Scenario: Per-path override selection
- GIVEN `fj.env` and `fj-owner2.env` both exist
- WHEN the helper runs with `path=owner2/repo`
- THEN it prints the credentials from `fj-owner2.env`

#### Scenario: No token available
- GIVEN no env file matches and `FJ_TOKEN` is unset
- WHEN the helper runs
- THEN it exits non-zero and prints nothing

#### Scenario: Output is exactly the two keys
- GIVEN an env file containing unrelated variables
- WHEN the helper runs
- THEN stdout contains exactly `username=` and `password=` and nothing else

### Requirement: Additive scaffold integration

The tooling MUST gate the forgejo contract behind `.oczjflow-forgejo`, an
explicit `--forgejo` flag, or forgejo host detection in the org's clones.
When enabled, scaffold SHALL write script and tmp directories with the modes
defined by this spec and SHALL report the forgejo contract state alongside
the GitHub one.

#### Scenario: Scaffold without opt-in
- GIVEN an org whose clones reference only non-forgejo hosts and no marker
- WHEN `oczjflow init` runs
- THEN no forgejo marker, script, or gitconfig edit occurs

#### Scenario: Scaffold with opt-in
- GIVEN `--forgejo` is passed
- WHEN `oczjflow init` runs
- THEN `tmp/` exists mode 700, `scripts/` exists mode 700,
  `scripts/fj-git-credential` is installed mode 755, and the printed output
  contains the token-creation command and the wiring line and no secret

#### Scenario: Marker honoured on re-init
- GIVEN `.oczjflow-forgejo` exists
- WHEN `init` is re-run
- THEN the forgejo scaffolding persists and reports still print

### Requirement: Git wiring is longest-prefix and non-clobbering

Documentation and scaffold output SHALL direct users to wire the helper as a
host-scoped `credential.https://<host>.helper`. No tool SHALL overwrite a
user's existing host credential helper. Git's longest-prefix matching SHALL
be sufficient to express per-remote overrides without editing the helper
invocation, and the helper's internal `path=` selection SHALL take effect
with a single helper line.

#### Scenario: Two remotes, one host, two tokens
- GIVEN a clone with `owner/repo` and `other/repo` remotes on one host
- WHEN the helper is wired once for the host
- THEN pushes to each path authenticate with the matching env file

### Requirement: Sandbox injection is provider-only

The image SHALL ship the helper; the operator/create path SHALL inject
`FJ_TOKEN` into sandboxes exclusively through the provider mechanism. The
base egress policy SHALL NOT be widened for this feature. Anonymous read
access SHALL work without any token.

#### Scenario: Sandbox without provider
- GIVEN a sandbox created without the forgejo provider
- WHEN the agent performs anonymous API reads and `git ls-remote`
- THEN both succeed

#### Scenario: Sandbox with provider
- GIVEN a sandbox created with the forgejo provider injecting `FJ_TOKEN`
- WHEN the agent pushes
- THEN the helper works from the injected environment without baking the
  token into the image or remote URL

### Requirement: No token material in artifacts

No real hostname, organization name, path, or credential may appear in specs,
fixtures, rendered docs, status output, or commit messages produced by this
change. Fixtures MUST use placeholder hosts and synthetic tokens.

#### Scenario: Fixture scan
- GIVEN the change's test fixtures and this spec
- WHEN the repo's secret/hostname scanner runs over them
- THEN no findings are reported
