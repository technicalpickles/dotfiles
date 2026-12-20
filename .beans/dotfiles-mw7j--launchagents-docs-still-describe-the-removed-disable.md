---
# dotfiles-mw7j
title: LaunchAgents docs still describe the removed disable-spotlight agent
status: todo
type: task
priority: low
created_at: 2026-12-20T05:00:00Z
updated_at: 2026-12-20T05:00:00Z
---

ADR 0010 superseded the disable-spotlight LaunchAgent (it breaks Alfred) and its plist is gone, but LaunchAgents/README.md keeps an "Available Agents" entry for it and uses it as the example in Setup, Testing and Troubleshooting, and LaunchAgents/TESTING.md is written around it (mdutil steps included). An agent copying those examples would load a plist that doesn't exist or turn Spotlight off. Its test script and TEST-RESULTS.md were removed in the scripts/test-every-test-runs.sh change.

## Checklist

- [ ] Drop the disable-spotlight entry from LaunchAgents/README.md
- [ ] Rewrite the README and TESTING.md examples around a live agent (cbm-reindex or karabiner-wake-fix)
