---
# dotfiles-r2vf
title: Verify the install end to end on container and work-coder
status: todo
type: task
created_at: 2026-12-20T03:00:00Z
updated_at: 2026-12-20T03:00:00Z
---

Only claude-code-remote has a real verification (the verify-claude-code-remote skill). install.sh --yes --role NAME is untested on the other roles.

## Checklist

- [ ] CI job that runs install.sh --yes --role container in a Linux container and checks the same things as validation checks 1 to 8 (mise, tool set, skills, claude config).
- [ ] Decide how to verify work-coder (a Coder workspace) and write the recipe in the dotfiles-roles skill.
- [ ] Say in doc/architecture.md which roles have a verification and which don't.
