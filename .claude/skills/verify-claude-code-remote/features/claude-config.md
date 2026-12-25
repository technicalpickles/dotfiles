# Claude config, plugins and MCP

`claudeconfig.sh` writes `~/.claude` from the repo, merged for the role. On remote there is no statusline, no sandbox, and no MCP servers or skift plugin.

## Sub-features

- `config-role` role settings applied (sandbox off, `statusLine` removed).
- `config-links` `CLAUDE.md`, `pstack-models.md` and `rules/` come from the checkout.
- `config-plugins` every `installPlugins` entry except skift enabled, no skift marketplace. The git plugin's primary-checkout guard is off, or it would deny every commit.
- `config-mcp` `claude mcp list` is empty.

## How to get to it (user POV)

- Start a cloud session and look at `/mcp` and `/plugin`.

## Driving it with the claude-code-remote tools

Preconditions: fresh child session.

- **Role.** Check 2: `~/.pickles` points at the checkout, `sandbox.enabled` is false, no `statusLine`.
- **Links.** Check 7: `readlink` on the two files, and the `rules/` listing.
- **Plugins, MCP.** Check 8: `claude mcp list`, and the enabled plugins in `~/.claude/settings.json`.

## Gotchas

- `qmd`, `codebase-memory-mcp` and the skift plugin each failed to connect in round 1 (ECONNREFUSED, ENOENT). They are excluded with `excludeRoles: ["claude-code-remote"]` in `claude/mcp-servers.jsonc` and `claude/marketplaces.jsonc`. A new server added without it comes back as a failure here.
- The parent session you drive from can still list failing servers in its own ambient notices. Only the child's `claude mcp list` counts.
- A role file's `null` key (`statusLine`) is dropped after the merge by `claudeconfig.sh`; if `statusLine` shows up, that jq step broke.
