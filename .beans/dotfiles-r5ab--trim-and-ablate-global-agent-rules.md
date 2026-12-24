---
# dotfiles-r5ab
title: Trim global agent rules and ablate what is left on Sonnet
status: in-progress
type: task
priority: normal
created_at: 2026-12-24T23:20:00Z
updated_at: 2026-12-24T23:20:00Z
---

Audit `claude/rules/` with Sonnet as the common denominator: cut text that is stale, wrong or already enforced, then check by blinded runs that the remaining rules change behavior.

## Checklist

- [x] Fix the contradiction between merging.md and the picklestack Stop hook ("what's unverified")
- [x] Fix the claude-headless path and the upstream-tracking role scope
- [x] Trim background and enforced text
- [ ] Ablation runs on Sonnet
- [ ] Rerun the survivors on Opus
- [ ] Add hooks for signing bypass and inline env vars, and the "Merging is yours" phrase to the CI hook
- [ ] Add wait-for-it to installPlugins
