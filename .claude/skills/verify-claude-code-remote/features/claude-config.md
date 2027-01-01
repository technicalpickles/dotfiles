# Claude config, plugins and MCP

`claudeconfig.sh` writes `~/.claude` from the repo, merged for the role. On remote there is no statusline, no sandbox, and no MCP servers or skift plugin.

## Sub-features

- `config-role` role settings applied (sandbox off, `statusLine` removed).
- `config-links` `CLAUDE.md`, `pstack-models.md` and `rules/` come from the checkout.
- `config-plugins` every `installPlugins` entry except skift enabled, no skift marketplace. The git plugin's primary-checkout guard is off, or it would deny every commit.
- `config-mcp` `claude mcp list` is empty.
- `config-git-identity` `~/.gitconfig` is our symlink, with our identity.

## How to get to it (user POV)

- Start a cloud session and look at `/mcp` and `/plugin`.

## Driving it with the claude-code-remote tools

Preconditions: fresh child session.

- **Role.** Check 2: `~/.pickles` points at the checkout, `sandbox.enabled` is false, no `statusLine`.
- **Links.** Check 7: `readlink` on the two files, and the `rules/` listing.
- **Plugins, MCP.** Check 8: `claude mcp list`, and the enabled plugins in `~/.claude/settings.json`.
- **Git identity.** Check 12: commits are authored with the repo's identity, not the platform's.

## Gotchas

- `~/.gitconfig` must stay a real file. The platform won't read it through a symlink out of the home directory, and logs "Failed to apply git identity" on every start (#213). The reason is only in `/tmp/environment-manager.out`: `openat: path escapes from parent`. `gitconfig.sh` adds our settings to the image's file instead. The platform then writes Claude's name and email into it (`config_rewritten=true`), so ours must come from an include below them. The first version set them directly, and a fresh session came up with `noreply@anthropic.com`.
- Commits are signed with the platform's key (`/tmp/code-sign`), which GitHub only verifies when the committer is `noreply@anthropic.com`. So Claude is the committer and we are the author. With anyone else as committer, the platform's `~/.claude/stop-hook-git-check.sh` tells agents to rewrite the author to Claude too.
- `qmd`, `codebase-memory-mcp` and the skift plugin each failed to connect in round 1 (ECONNREFUSED, ENOENT). They are excluded with `excludeRoles: ["claude-code-remote"]` in `claude/mcp-servers.jsonc` and `claude/marketplaces.jsonc`. A new server added without it comes back as a failure here.
- The parent session you drive from can still list failing servers in its own ambient notices. Only the child's `claude mcp list` counts.
- A role file's `null` key (`statusLine`) is dropped after the merge by `claudeconfig.sh`; if `statusLine` shows up, that jq step broke.
