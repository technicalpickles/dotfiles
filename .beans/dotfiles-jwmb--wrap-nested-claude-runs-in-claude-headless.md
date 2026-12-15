---
# dotfiles-jwmb
title: Wrap nested claude runs in claude-headless
status: in-progress
type: task
created_at: 2026-12-15T15:15:47Z
updated_at: 2026-12-15T15:15:47Z
---

Nested claude from a sandboxed or env-leaking Bash fails (sandbox_apply EPERM). Added bin/claude-headless (detached tmux, clean env), test, CI job, rule.
