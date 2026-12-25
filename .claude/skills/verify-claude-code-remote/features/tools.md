# Tools

Cloud sessions get a lean mise tool set. Terminal-UI tools, `op` and the skift and cship builds don't belong there.

## Sub-features

- `tools-mise` mise is bootstrapped from the GitHub release.
- `tools-set` only the `dotfiles.toml` and `path.toml` links exist in `config/mise/conf.d/`.
- `tools-installed` everything in that set installed.
- `tools-path` a command run by the Bash tool gets mise's copy, not the image's.

## How to get to it (user POV)

- Open any cloud session on the Dotfiles environment and run `mise --cd ~ ls`.

## Driving it with the claude-code-remote tools

Preconditions: a fresh child session (check 0 PASS).

- **Version.** Check 1: `mise --version` prints 2026.12.x. Pinned by `MISE_VERSION` in `install.sh`.
- **Set.** Check 4: `ls config/mise/conf.d`. Role gating is `link_tool_set` in `miseconfig.sh`; sets are `home/`, `macos/`, `not-remote/`.
- **Installed.** Check 5: `mise --cd ~ ls --missing` is empty and the must-be-absent tools aren't listed.
- **Agent PATH.** Check 11: `scripts/check-agent-path.sh` in this skill compares every mise shim with what the shell finds.

## Gotchas

- Check 5 asks mise what's installed, so it passes even when agents can't reach any of it (#212). Only check 11 covers that.
- A shell startup file can't set the agent's PATH. Claude Code sources `~/.bashrc` but keeps only its functions, options and aliases, then sets PATH back to its own process's PATH. Sourcing `.bashrc` by hand looks like it works, and a fresh session still fails. The PATH comes from a `SessionStart` hook in `claude/roles/claude-code-remote.jsonc` that writes to `$CLAUDE_ENV_FILE`. Test with a fresh child.
- In this repo `node` is the version `mise.toml` pins, not the global one. The first call installs it.
- Extra tools (bun, rust, xurl, pkl) show in `mise ls` from the base `dotfiles.toml`. Not a failure; the prompt lists what must be absent.
- A missing tool with an attestation or download error means a blocked host. Compare against the allowlist in Doctor. Known hosts: `tuf-repo-cdn.sigstore.dev`, `tuf-repo.github.com`, `downloads.sqlc.dev`, `mise.jdx.dev`.
- Don't add a per-repo `mise install` to the setup script. almanac builds `cargo-nextest` and `sqlx-cli` from source and it is slow.
