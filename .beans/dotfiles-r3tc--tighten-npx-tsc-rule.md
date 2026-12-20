---
# dotfiles-r3tc
title: Remove the npx tsc allow rule from the node stack
status: completed
type: task
created_at: 2026-12-20T03:00:00Z
updated_at: 2026-12-20T03:00:00Z
---

claude/stacks/node.jsonc allows npx tsc:*. ADR 0078 routes tsc and prettier through bin/local-bin, and the allow rule still lets an agent run the bare form that fell through to the image's TypeScript 6.

## Checklist

- [x] Replace the rule with npm run typecheck and bin/prettier, or deny the bare form.
- [x] Rerun claudeconfig.sh and check the merged permissions.

Done in #193.
