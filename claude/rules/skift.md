<!-- dotpickles_role: home -->

## Backlog: Use skift, Not Taskwarrior

skift is the backlog. The `skift` skill from the upstream plugin teaches the CLI and the graph; this rule covers only what is specific to this setup. Taskwarrior is read-only: a hook denies `task` commands that write.

**Why:** the backlog moved to skift on 2026-12-10 ([ADR 0072](../../doc/adr/0072-skift-replaces-taskwarrior.md)). Writing to taskwarrior now would split it.

**How to apply:**

- Backlog questions ("what's next", "add a task", follow-ups found while working) go to `skift`, not to TaskCreate/TodoWrite or memory. A repo's CLAUDE.md names its project.
- Cite a node as `slug#N` (stable), and in a commit with a trailer: `Skift: slug#N`.
- Dates: label `due:YYYY-MM-DD` or `scheduled:YYYY-MM-DD`; `bin/skift-due` lists them. A wait date is `skift hold <ref> --reason "until YYYY-MM-DD"`.
- An old taskwarrior UUID in a commit or doc: `skift search <uuid>` finds the node it became. Completed tasks were not imported; `task <uuid> info` still reads them.
- Never run `skift admin ... --help`: it prints the database password (steading-ai/skift#190).
