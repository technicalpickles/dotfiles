# 80. Link only what a cloud session uses

Date: 2026-12-25

## Status

Accepted

Extends [ADR 0076](0076-lean-cloud-role-skips-what-cannot-run.md).

## Context

ADR 0076 stopped the `claude-code-remote` role from starting services that can't run there. The install still linked all of `home/` and `config/`: tmux, vim, Hammerspoon, Ghostty, a `gh` config that asks for SSH. None of it is used in a cloud session, and agents read what they find. The `~/.gitconfig` link broke something too. The platform won't read that file through a symlink, so every session logged "Failed to apply git identity" (#213), and agents kept reporting it.

## Decision

On `claude-code-remote`:

- `link_directory_contents` works from an allowlist: `config/mise`, and `home/.gitignore`, which our git settings point at. Everything else in `home/` and `config/` is skipped.
- `~/.gitconfig` stays the image's own file. `gitconfig.sh` turns signing off and includes `common`, `claude-agent-common` and `home-identity`. The identity has to come from an include. Once the platform can read the file, it sets `user.name` and `user.email` to Claude's after our setup, and git reads the includes after those lines.
- `install.sh` skips `sshconfig.sh`, `taskrc.sh` and the vim submodule.
- A permission stack can name roles in `excludeRoles`. The stacks for skift, taskwarrior, Xcode, Colima, Homebrew, Obsidian, nvim and codebase-memory-mcp skip this role. So do three marketplaces with no plugin installed from them, and the herdr plugin.

`scripts/test-cloud-install.sh` fails when a new file gets linked there without being added to the allowlist.

## Consequences

### Positive

- An agent that looks around a cloud session finds only things that work there.
- The platform can read `~/.gitconfig`, so it no longer logs the error.

### Negative

- A new file that cloud sessions do need has to be added to the allowlist in `functions.sh`.
- Cloud commits stay unsigned. The platform's key only verifies when the committer is `noreply@anthropic.com`. Tested on GitHub: with us as author and Claude as committer a signed commit is Verified, and with us as both it is not (`unknown_key`).
- The image's `.bashrc` and git settings now apply, so a platform change to them reaches our sessions.
