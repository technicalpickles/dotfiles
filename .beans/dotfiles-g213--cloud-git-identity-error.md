---
# dotfiles-g213
title: Find the cause of "Failed to apply git identity" in cloud sessions
status: completed
type: bug
priority: normal
created_at: 2026-12-25T05:32:57Z
updated_at: 2026-12-25T05:32:57Z
---

https://github.com/technicalpickles/dotfiles/issues/213

Cause: our `~/.gitconfig` symlink. `/tmp/environment-manager.out` has the error that `env-manager.log` drops: `git identity: read global git config: openat: path escapes from parent`. The platform refuses to follow a link out of the home directory.

Control: a session on the Default environment (no setup script, plain `~/.gitconfig`, same runner version) logged "Applied git identity".

Decision: no config change. Our identity is already in place, and on the control the step changed nothing (`config_rewritten=false`, `coauthor_hooks=false`). The control's Claude identity came from the image's own `~/.gitconfig`. Making `~/.gitconfig` a real file would only quiet the log, and would let the platform edit our git config. The `verify-claude-code-remote` skill now says the line is expected, and check 12 covers the identity.

Side effect of the same symlink, separate from the error: it replaces the image's `~/.gitconfig`, which turns on commit signing, so cloud commits are unsigned. Main doesn't require signatures.

## Checklist

- [x] Compare with a session that has no dotfiles setup
- [x] Record it in the verify skill
