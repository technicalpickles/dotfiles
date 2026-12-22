---
# dotfiles-ktjw
title: Make LaunchAgent failures visible in dotfiles-doctor
status: in-progress
type: feature
created_at: 2026-12-22T14:56:50Z
updated_at: 2026-12-22T14:56:50Z
---

Broken background jobs should fail bin/dotfiles-doctor instead of going unnoticed.

## Checklist
- [ ] launchagent-run stamps successful runs; scheduled plists use it
- [ ] dotfiles-doctor checks loaded, last run, staleness
- [ ] slacrawl-sync warns on bad counts, with tests
- [ ] ccusage-refresh finds npx under launchd
- [ ] load-agent-ssh-keys waits for Automic Vault at login
