---
# dotfiles-r6mv
title: Keep the mise bootstrap version in install.sh current
status: completed
type: task
created_at: 2026-12-20T03:00:00Z
updated_at: 2026-12-20T03:00:00Z
---

install.sh pins MISE_VERSION for the cloud bootstrap (ADR 0074). It is bumped by hand, so it will go stale.

## Checklist

- [x] Add a renovate regex manager for the MISE_VERSION line, or read it from config/mise.
- [x] Verify with a verify-claude-code-remote run after the first bump.

Done in #192.
