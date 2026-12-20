---
# dotfiles-mw7j
title: LaunchAgents docs still describe the removed disable-spotlight agent
status: completed
type: task
priority: low
created_at: 2026-12-20T05:00:00Z
updated_at: 2026-12-20T05:20:00Z
---

ADR 0010 superseded the disable-spotlight LaunchAgent (it breaks Alfred) and its plist is gone, but LaunchAgents/README.md keeps an "Available Agents" entry for it and uses it as the example in Setup, Testing and Troubleshooting, and LaunchAgents/TESTING.md is written around it (mdutil steps included). An agent copying those examples would load a plist that doesn't exist or turn Spotlight off. Its test script and TEST-RESULTS.md were removed in the scripts/test-every-test-runs.sh change.

## Checklist

- [x] Drop the disable-spotlight entry from LaunchAgents/README.md
- [x] Rewrite the README examples around a live agent (agent-ssh-keys: runs at load and logs to /tmp), and fold TESTING.md into the README's Testing and Troubleshooting
- [x] Document com.pickles.ccusage-refresh, which the README never listed
