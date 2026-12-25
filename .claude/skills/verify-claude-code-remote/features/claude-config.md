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

- Every start and resume logs "Failed to apply git identity" in `/tmp/env-manager.log`. The reason is only in `/tmp/environment-manager.out`: `read global git config: openat: path escapes from parent`. The platform refuses to follow our `~/.gitconfig` symlink out of the home directory. The error itself is harmless while check 12 passes: setup carries on past it, and our identity is already set (#213). The step can also rewrite `~/.gitconfig` and add a hook that credits the account owner as co-author; a control session with a plain `~/.gitconfig` logged `config_rewritten=false` and `coauthor_hooks=false`, so nothing was lost. If a control ever logs `true` for either, look again. If check 12 fails, it isn't: commits would go out with the wrong author or none.
- Commits from these sessions are unsigned. That's our symlink, not the error above: it replaces the image's `~/.gitconfig`, which turns on SSH signing through `/tmp/code-sign`. That signer still works here, but the key is the platform's, so GitHub shows those commits as Unverified unless the committer is `noreply@anthropic.com`, according to the platform's own `~/.claude/stop-hook-git-check.sh`. That script also tells agents to rewrite the author to Claude when signing is on, so leave signing off.
- `qmd`, `codebase-memory-mcp` and the skift plugin each failed to connect in round 1 (ECONNREFUSED, ENOENT). They are excluded with `excludeRoles: ["claude-code-remote"]` in `claude/mcp-servers.jsonc` and `claude/marketplaces.jsonc`. A new server added without it comes back as a failure here.
- The parent session you drive from can still list failing servers in its own ambient notices. Only the child's `claude mcp list` counts.
- A role file's `null` key (`statusLine`) is dropped after the merge by `claudeconfig.sh`; if `statusLine` shows up, that jq step broke.
