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

Decision: first documented as harmless, which it was, but every cloud agent would still trip over it. Fixed in dotfiles-lk80: `~/.gitconfig` stays a real file on this role.

## Checklist

- [x] Compare with a session that has no dotfiles setup
- [x] Record it in the verify skill
