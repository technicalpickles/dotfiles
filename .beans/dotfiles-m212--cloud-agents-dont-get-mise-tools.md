---
# dotfiles-m212
title: Cloud agents don't get the tools mise installs
status: completed
type: bug
priority: normal
created_at: 2026-12-25T05:32:57Z
updated_at: 2026-12-25T05:32:57Z
---

https://github.com/technicalpickles/dotfiles/issues/212

Cause: Claude Code sets the agent's PATH to its own process's PATH, which the cloud platform fixes before `install.sh` runs. It sources `~/.bashrc` for functions, options and aliases only, so the early return the issue blames doesn't matter. A `.bashrc` fix (47ca979) passed when sourced by hand and failed in a fresh session.

Fix: a `SessionStart` hook in `claude/roles/claude-code-remote.jsonc` writes the PATH to `$CLAUDE_ENV_FILE`, which Claude Code reads afterwards. `home` and `work` set `GIT_SSH_COMMAND` the same way.

## Checklist

- [x] Confirm the cause
- [x] Set the PATH in the cloud role only
- [x] Regression test, `scripts/test-cloud-agent-path.sh`
- [x] Check 11 in `verify-claude-code-remote`
- [x] Verify in a fresh cloud session (7b96947: checks 0 to 12 pass, 43 of 43 tools)
