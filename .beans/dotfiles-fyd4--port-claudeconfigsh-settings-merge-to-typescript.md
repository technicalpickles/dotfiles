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
- [ ] Wire claudeconfig.sh to call it; delete bash generate_settings + merge_auto_mode
- [ ] Verify node is available at bootstrap for every role
- [ ] Docs: claude/README.md
