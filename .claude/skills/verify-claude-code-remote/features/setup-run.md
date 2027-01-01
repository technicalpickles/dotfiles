# Fresh setup run and cache

The environment's setup script runs `install.sh --yes --role claude-code-remote` once per microVM build. A session can reuse an earlier build, so a green run proves nothing until it is shown to be fresh.

## Sub-features

- `setup-fresh` the install ran for this session, not a cached one.
- `setup-time` the install finishes in about a minute.

## How to get to it (user POV)

- Start a cloud session on the Dotfiles environment (claude.ai/code, mobile, desktop).
- Edit the setup script in the environment settings.

## Driving it with the claude-code-remote tools

Preconditions: Doctor passes; you know the current cache-bust line from `get_environment`.

- **Bust the cache.** Run `update_environment` with the full script and a new `# cache-bust: <UTC ISO8601>` first line. The user approves a card. `get_environment` shows the new line.
- **Start.** Run `create_session` with the prompt. Check 0 runs `check-fresh.sh`, which reads whether the platform ran the setup script or skipped it.
- **Time it.** Check 9 reads the init start and end in `/tmp/env-manager.log`. Round 4 took about 48s.

## Gotchas

- Round 3 reused round 1's install (timestamps 00:24 to 00:25, session at 01:34). The checkout was current and install outputs were stale, so checks 5, 6 and 8 failed with no code regression. The cache-bust edit is what fixed it (round 4, fresh).
- Don't judge freshness from file or install times. A mise shim installs a missing tool on first use, so an old build can look new.
- Cache keying is inferred from behavior, not from docs. If a bust doesn't give a fresh run, read `read_documentation` topic `environment.setup_script`.
