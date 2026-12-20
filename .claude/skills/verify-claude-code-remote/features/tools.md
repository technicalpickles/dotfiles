# Tools

Cloud sessions get a lean mise tool set. Terminal-UI tools, `op` and the skift and cship builds don't belong there.

## Sub-features

- `tools-mise` mise is bootstrapped from the GitHub release.
- `tools-set` only the `dotfiles.toml` and `path.toml` links exist in `config/mise/conf.d/`.
- `tools-installed` everything in that set installed.

## How to get to it (user POV)

- Open any cloud session on the Dotfiles environment and run `mise --cd ~ ls`.

## Driving it with the claude-code-remote tools

Preconditions: a fresh child session (check 0 PASS).

- **Version.** Check 1: `mise --version` prints 2026.12.x. Pinned by `MISE_VERSION` in `install.sh`.
- **Set.** Check 4: `ls config/mise/conf.d`. Role gating is `link_tool_set` in `miseconfig.sh`; sets are `home/`, `macos/`, `not-remote/`.
- **Installed.** Check 5: `mise --cd ~ ls --missing` is empty and the must-be-absent tools aren't listed.

## Gotchas

- Extra tools (bun, rust, xurl, pkl) show in `mise ls` from the base `dotfiles.toml`. Not a failure; the prompt lists what must be absent.
- A missing tool with an attestation or download error means a blocked host. Compare against the allowlist in Doctor. Known hosts: `tuf-repo-cdn.sigstore.dev`, `tuf-repo.github.com`, `downloads.sqlc.dev`, `mise.jdx.dev`.
- Don't add a per-repo `mise install` to the setup script. almanac builds `cargo-nextest` and `sqlx-cli` from source and it is slow.
