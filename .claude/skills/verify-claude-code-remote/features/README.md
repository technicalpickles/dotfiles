# Cloud environment verification map

Index for `verify-claude-code-remote`. Read this, then the feature file for any check you need to judge.

## Baseline preconditions

- A Claude Code session with the `claude-code-remote` MCP tools (`create_session`, `get_session`, `list_events`, `get_environment`, `update_environment`, `archive_session`).
- The `Dotfiles` environment, `env_0171dPgSqeMPNa5kmRtXVJhw`. Run the Doctor in `../SKILL.md` first.
- The change under test is on `main`, or pushed to a named branch for `source_revision`.

## Driving conventions

- Every run is a new child session. Never drive or archive a session you didn't start.
- The child gets [../validation-prompt.md](../validation-prompt.md) verbatim, with only the revision and tag filled in.
- Read verdicts with `list_events` `kinds: ["result"]`, never from the child's own summary line alone.

## Proof and skip reporting

- Proof is the child's per-check evidence line, saved under `../runs/`.
- UNSURE and skipped checks are reported as such. The skift and almanac checkouts can't be verified (one source per `create_session`).

## Features

| Feature                     | Checks         | File                                 |
| --------------------------- | -------------- | ------------------------------------ |
| Fresh setup run and cache   | 0, 9           | [setup-run.md](setup-run.md)         |
| Tools                       | 1, 4, 5, 11    | [tools.md](tools.md)                 |
| Skills                      | 6              | [skills.md](skills.md)               |
| Claude config, plugins, MCP | 2, 3, 7, 8, 12 | [claude-config.md](claude-config.md) |
| Typecheck                   | 10             | [typecheck.md](typecheck.md)         |
