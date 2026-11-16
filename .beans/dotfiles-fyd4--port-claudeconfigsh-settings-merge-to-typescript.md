---
# dotfiles-fyd4
title: Port claudeconfig.sh settings merge to TypeScript
status: in-progress
type: feature
created_at: 2026-11-16T21:17:23Z
updated_at: 2026-11-16T21:17:23Z
---

Replace bash generate_settings (723 jq spawns, ~8s) with claude/generate-settings.mts (~0.2s). Golden test bin/test-generate-settings diffs old vs new per role.

## Checklist
- [x] Port merge to pure buildSettings() with CONTRIBUTES table
- [x] Golden test (14 role/variant cases byte-identical, real overlay identical)
- [x] Wire claudeconfig.sh to call it; delete bash generate_settings + merge_auto_mode (node >= 22.18 prerequisite added)
- [x] Node at bootstrap: install.sh now skips claudeconfig.sh with a message when node is missing, and claudeconfig.sh checks >= 22.18
- [x] Docs: claude/README.md
- [ ] Replace the golden test (diffs against LEGACY_REV bb7702b) with node:test unit tests on buildSettings, then delete bin/test-generate-settings
- [x] Quick fixes: SSH check opt-in (--check-ssh, ADR 0071), drop `claude mcp get`, bypass mise shim for jq/python3
- [ ] Port configure_mcp_servers and read_json users (marketplaces, cloud/local-project-setup) if still worth it

## Notes

- 2026-11-16: first port was based on a stale `worktrees/main` copy and missed `pluginConfigs` (added in c662bc5, #130). The golden seed now includes it; always port from the checkout you diff against.
- 2026-11-16: whole claudeconfig.sh in a throwaway HOME with claude/git/herdr stubbed: 5.8s before the quick fixes, 1.3s after. Not counted there: `claude mcp get` (26-31s x 7 servers) and the SSH check (14s), both now off the default path.
