---
# dotfiles-but1
title: Manage bk and bktide with mise
status: in-progress
type: task
created_at: 2026-12-08T18:18:04Z
updated_at: 2026-12-08T18:18:04Z
---

Pin aqua:buildkite/cli and npm:bktide in config/mise/conf.d/dotfiles.toml so Coder workspaces get them (pickleton gt-xznd). Replaces npx bktide.

## Checklist
- [x] Both install and run from the pinned versions
- [ ] npm run lint passes (no node_modules in the worktree; CI covers it)
- [ ] PR opened
