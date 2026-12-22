---
# dotfiles-gq8i
title: Archive Slack Desktop messages twice a day with slacrawl
status: completed
type: feature
created_at: 2026-12-22T14:45:13Z
updated_at: 2026-12-22T14:45:13Z
---

Home-role LaunchAgent running bin/slacrawl-sync at 12:00 and 21:00. Skips when Slack's saved messages haven't changed, because every slacrawl sync appends to a change journal it can't compact yet.
