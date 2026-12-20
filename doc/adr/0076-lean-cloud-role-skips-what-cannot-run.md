# 76. Skip what cannot run on the claude-code-remote role

Date: 2026-12-20

## Status

Accepted

Builds on [ADR 0040](0040-claude-code-remote-role.md) and [ADR 0068](0068-role-scoped-plugin-disables-and-craftdesk-removal.md).

## Context

Cloud sessions are driven from the Claude web, desktop or mobile apps. No terminal shows a status line, and the microVM has none of the local services the MCP servers need. A first validation run showed `qmd` refusing connections, `codebase-memory-mcp` missing from `PATH` and the skift plugin failing to start. Each was a failure on every session start.

## Decision

On `claude-code-remote`:

- MCP servers and plugin marketplaces that can't run name the role in `excludeRoles` (`claude/mcp-servers.jsonc`, `claude/marketplaces.jsonc`). `claude/configure-marketplaces.sh` skips plugins from an excluded marketplace. Today that excludes `qmd`, `codebase-memory-mcp` and the skift plugin. skift manages itself inside its own repo.
- `claude/roles/claude-code-remote.jsonc` sets `statusLine: null`, and `claudeconfig.sh` drops top-level `null` keys after the role merge.
- The skill lock is copied to `~/.agents/.skill-lock.json`, not linked, so tool runs that rewrite timestamps don't dirty the tracked file. Other roles keep the link.
- The skills restore groups by source and passes `< /dev/null`, because `npx skills add` inside a `jq | while read` loop reads the pipe and ends the loop after the first source. `scripts/test-skills-restore.sh` covers it in CI.

## Consequences

### Positive

- A fresh cloud session reports no failing MCP servers.
- All 42 locked skills install on the role.

### Negative

- Adding an MCP server or marketplace means stating its `excludeRoles` (`[]` for every role). `scripts/test-exclude-roles.sh` fails in CI when an entry omits it or names an unknown role.
- The cloud copy of the skill lock drifts from the repo until a normal session updates the repo file.
