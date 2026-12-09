## Privacy and publication

Public projects must not publish local network configuration, personal
identifiers, or binding values. The privacy policy is local:

```text
<org-root>/.opencode/privacy.yml
```

It is created by `oczjflow privacy init` and is never committed. The committed
`templates/privacy.example.yml` documents the schema with placeholders only.

Modes:

- `public`: sanitized specifications are committed and public history is the
  canonical record.
- `private`: specifications stay in the private annex; the public repository
  may contain a sanitized summary.
- `summary`: sanitized summaries live under `docs/specs/`.

Private annex:

- Use a separate private clone referenced by `OCZJFLOW_PRIVATE_SPECS` or the
  policy's `private_specs`. Do not use a git submodule.
- Bindings live at
  `bindings/<project>/<spec-id>/<environment>.yaml` and are mode 600.
- Public specs use `${PLACEHOLDER}` values; `binding.example.yaml` documents
  the keys with safe examples.
- `oczjflow spec bind` creates or updates a binding.
- `oczjflow spec render <id> [--env <name>]` writes a local, mode-600 rendered
  copy under `.opencode/tmp`. Never commit it.

Enforcement:

- `oczjflow privacy scan <org> --staged --check` scans staged content.
- `oczjflow privacy install-hook <org> --repo <path>` installs `pre-commit` and
  `commit-msg` hooks.
- `oczjflow privacy scan <org> --range <base>..HEAD --check` is the CI
  backstop for `--no-verify` bypasses.
- Linked worktrees are accepted when their common git directory belongs to an
  organization repository, so the installed hooks and `--repo <worktree>` scan
  the checked-out content.
- `oczjflow privacy status <org> --repo <path>` reports policy, hook, binding,
  and scan state.

Publication:

- `oczjflow spec publish <id> --mode public|private|summary` enforces the mode.
- Public artifacts must contain placeholders only.
- A project that later becomes public publishes current specs with a history
  digest, or imports a sanitized spec history. Private hashes and URLs are
  never published.

History:

- `oczjflow privacy backup <org> --repo <path> --out <secure-path>` creates and
  verifies a `git bundle --all` backup outside the repository.
- `oczjflow privacy rewrite <org> --repo <path> --mapping <file> --bundle <file> --dry-run`
  counts matches without changing objects.
- A real rewrite runs on a mirror with `git filter-repo`, verifies every commit,
  and prints `--force-with-lease` guidance. Forks and mirrors may retain old
  objects; coordinate before publishing.

No policy means no enforcement: existing behavior is unchanged and privacy
status is advisory.
