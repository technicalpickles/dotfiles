---
# dotfiles-r5ex
title: Check excludeRoles coverage for MCP servers and marketplaces
status: completed
type: task
created_at: 2026-12-20T03:00:00Z
updated_at: 2026-12-20T03:00:00Z
---

ADR 0075's check covers mise sets only. A new MCP server or marketplace added without excludeRoles fails on the cloud role at session start, which is how qmd, codebase-memory-mcp and the skift plugin failed.

## Checklist

- [x] Require each entry in claude/mcp-servers.jsonc and claude/marketplaces.jsonc to state its roles (excludeRoles or an explicit all).
- [x] Add the check to scripts/ and CI, with a failing fixture.
- [x] Mention it in the dotfiles-roles skill.

Done in #191.
