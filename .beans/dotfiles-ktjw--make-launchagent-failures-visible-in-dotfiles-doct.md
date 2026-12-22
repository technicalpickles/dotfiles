---
# dotfiles-ktjw
title: Make LaunchAgent failures visible in dotfiles-doctor
status: completed
type: feature
priority: normal
created_at: 2026-12-22T14:56:50Z
updated_at: 2026-12-22T15:06:59Z
---

Broken background jobs should fail bin/dotfiles-doctor instead of going unnoticed.

## Checklist
- [x] launchagent-run stamps successful runs; scheduled plists use it
- [x] dotfiles-doctor checks loaded, last run, staleness
- [x] slacrawl-sync warns on bad counts, with tests
- [x] ccusage-refresh finds npx under launchd
- [x] load-agent-ssh-keys waits for Automic Vault at login
