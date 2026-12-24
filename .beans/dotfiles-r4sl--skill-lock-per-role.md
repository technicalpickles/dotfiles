---
# dotfiles-r4sl
title: Decide whether the skill lock needs per-role handling off the cloud role
status: todo
type: task
created_at: 2026-12-20T03:00:00Z
updated_at: 2026-12-20T03:00:00Z
---

On claude-code-remote the lock is copied so the tracked agents/.skill-lock.json stays clean. Other roles still link it, so a tool run rewrites updatedAt on every entry (about 40) and dirties the tree. The open question from the cloud work was a role-specific lock.

## Checklist

- [ ] Measure how often a normal run churns the file on home and work.
- [ ] Choose: copy everywhere, a role-specific lock, or ignore updatedAt changes.
- [ ] Record the choice in ADR 0076.
