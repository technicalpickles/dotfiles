---
# dotfiles-lk80
title: Install only what a cloud session uses
status: completed
type: task
priority: normal
created_at: 2026-12-25T12:00:00Z
updated_at: 2026-12-25T12:00:00Z
---

The `claude-code-remote` install linked all of `home/` and `config/`, most of it for tools a cloud session doesn't have. The `~/.gitconfig` link also caused the error in #213. See ADR 0080.

## Checklist

- [x] Link only `config/mise` and `~/.gitignore`
- [x] Keep `~/.gitconfig` a real file, with our settings added
- [x] Set our identity through an include, because the platform rewrites the name and email after setup
- [x] Skip SSH, taskwarrior and the vim submodule
- [x] Leave out permission stacks, marketplaces and the herdr plugin that can't be used there
- [x] Test in CI, `scripts/test-cloud-install.sh`
- [x] Sign commits, with Claude as committer and us as author
- [x] Verify in a fresh cloud session (007b32c: checks 0 to 13 pass), and in one that reuses its build (identity still ours)
