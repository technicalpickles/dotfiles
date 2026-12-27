---
# dotfiles-v8nj
title: Role-scope or reword sandbox guidance in claude/rules now that home runs unsandboxed
status: todo
type: task
created_at: 2026-10-26T15:57:06Z
updated_at: 2026-10-26T15:57:06Z
---

ADR 0066 (PR 92) turned the command sandbox off for the home role, but rules that load into every home session still describe sandbox workarounds as current:

- claude/rules/worktrees.md: the 'branch config writes fail under the sandbox' bullet (re-run unsandboxed). Note the uncommitted edit from dotfiles-9tdl in the working tree touches this file; land or drop that first.
- claude/rules/sandbox-paths.md: allowWrite canonicalization and denial diagnosis. Still true for roles that sandbox (base default, work), noise for home.
- claude/rules/commit-signing.md: 'signing works inside the command sandbox' wording.
- dotfiles CLAUDE.md: the SSH-over-relay and 'claudeconfig.sh needs the sandbox off' notes.

Options: role-scope sandbox-only rules with <!-- dotpickles_role: ... --> markers (needs a claudeconfig.sh re-run), or reword them to say they apply only when the sandbox is on.

## Checklist

- [ ] Decide role-scope vs reword per file
- [ ] Settle the uncommitted dotfiles-9tdl worktrees.md edit
- [ ] Update the rules and CLAUDE.md
- [ ] Re-run ./claudeconfig.sh if markers changed
