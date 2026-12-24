---
# dotfiles-r1ma
title: Decide which mise sets apply to work, work-coder and container
status: completed
type: task
created_at: 2026-12-20T03:00:00Z
updated_at: 2026-12-20T03:00:00Z
---

ADR 0075 gates tools by set (home, macos, not-remote). work, work-coder and container take not-remote/ by default, and nobody decided that for them.

## Checklist

- [x] Write a role x set table (work-coder has no macOS and a Coder terminal; container is a devcontainer).
- [x] Add sets or predicates where the answer isn't not-remote.
- [x] Put the table in doc/architecture.md and extend scripts/test-mise-sets.sh to check each set has a predicate.

Done in #194.
