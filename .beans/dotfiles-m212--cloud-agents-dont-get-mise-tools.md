---
# dotfiles-m212
title: Cloud agents don't get the tools mise installs
status: in-progress
type: bug
priority: normal
created_at: 2026-12-25T05:32:57Z
updated_at: 2026-12-25T05:32:57Z
---

https://github.com/technicalpickles/dotfiles/issues/212

`home/.bashrc` returned before `mise activate` in a non-interactive shell, and that is the shell Claude Code reads the cloud agent's PATH from.

Fix: on `claude-code-remote`, the non-interactive branch activates mise shims and puts `~/.pickles/bin` first. Full activation was rejected: it leaves the image's `uv` ahead of mise's (`path.toml` puts `~/.local/bin` first) and copies mise's `cd` and prompt hooks into every agent shell.

## Checklist

- [x] Confirm the cause
- [x] Fix `home/.bashrc` for the cloud role only
- [x] Regression test, `scripts/test-bashrc-agent-path.sh`
- [x] Check 11 in `verify-claude-code-remote`
- [ ] Verify in a fresh cloud session
