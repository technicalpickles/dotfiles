# 72. skift replaces taskwarrior as the backlog

Date: 2026-12-10

## Status

Accepted

## Context

The personal backlog moves from taskwarrior to skift (steading-ai/skift), a task-graph service that runs on picklelab. Its CLI is `skift`, configured by `config/skift/config.json`.

Done by 2026-12-10:

- `bin/skift-import-taskwarrior` copied every pending and waiting task into skift (78 projects, 1107 tasks). Projects became lowercase slugs, tags became labels, H/M/L priority became p1/p2/p3, annotations became comments, and dependencies inside a project became edges. A map file at `~/.local/state/skift-import/taskwarrior-map.json` records which taskwarrior UUID became which `slug#N`. Completed and deleted tasks were not imported.
- The almanac that files tasks from session transcripts writes to skift.

Everything else still assumes taskwarrior: the agent rule (`claude/rules/taskwarrior.md`), the `Bash(task:*)` permissions, commit trailers, the in-flight page, a hold check in the almanac's repo, and the backlog lines in many repositories' CLAUDE.md files. Skift has no due, scheduled or wait dates. No pending task uses recurrence or `start`.

Skift's own Claude Code plugin (`skift@skift`, from the `steading-ai/skift` marketplace) ships the agent skill, an `epic` planning skill, the MCP server and, from v0.5.3, hooks. Its session-start hook reports ready work for every project whose `vcs_url` matches the checkout's git remote.

## Decision

These are the conventions every cutover change copies.

1. **References.** Cite a skift node as `slug#N`, for example `dotfiles#12`. Node numbers never change within a project, so `slug#N` is durable. Cite it in a commit with a trailer, `Skift: slug#N`, one line per node.
2. **Old taskwarrior UUIDs.** Every imported node gets a line `taskwarrior: <uuid>` (in its body or as a comment, whichever `skift search` covers), so `skift search <uuid>` finds the node an old commit or doc cites. Old citations are not rewritten.
3. **Dates.**
   - A due date becomes the label `due:YYYY-MM-DD`. `bin/skift-due` lists open nodes carrying one, soonest first, with overdue ones marked.
   - A scheduled date becomes the label `scheduled:YYYY-MM-DD`, listed the same way.
   - A wait date becomes `skift hold <ref> --reason "until YYYY-MM-DD"`. A hold does not expire. `bin/skift-due` also lists holds whose reason names a date that has passed, so they can be released.
   - Real date fields are an upstream request to steading-ai/skift.
4. **Projects and repositories.** A project whose slug names a repository, and its dotted sub-projects, carry that repository's clone URL as `vcs_url`, so the plugin's session-start hook shows the right work in each checkout. A repository's CLAUDE.md names its project in one line ("Backlog: skift project `<slug>`") and keeps nothing else about the tracker.
5. **Agent guidance.** The upstream `skift` skill teaches agents the CLI and graph. The home-role rule `claude/rules/skift.md` replaces `claude/rules/taskwarrior.md` and holds only what is specific to this setup: skift is the backlog, cite `slug#N`, the date labels, and that taskwarrior is read-only.
6. **Freeze.** When the rule change merges, taskwarrior becomes read-only for agents: a hook denies `task` commands that write (add, modify, annotate, denotate, done, delete, start, stop, import, edit, undo, purge, append, prepend, duplicate) and points at skift. Reads (`export`, `info`, `list`, `_get` and other reports) and `task sync` stay allowed.
7. **Removal.** After a freeze of at least a week with nothing written to taskwarrior: remove the taskwarrior plugin and hooks, the `task-sync` launch agent, `.taskrc`, taskwarrior-tui, the taskchampion sync server (archive its data first), and the almanac's taskwarrior code path. Keep `~/.task` as an archive: completed tasks exist only there.

## Consequences

### Positive

- Agents learn skift from the upstream skill, so this repository carries a rule of a few lines instead of a recipe skill.
- The session-start hook shows each checkout its own ready work, so repositories stop carrying tracker instructions.
- Old taskwarrior UUIDs in commits and docs still resolve, through `skift search`.

### Negative

- Date-driven work depends on running `bin/skift-due`. Nothing alerts on a due date until skift has dates or a scheduled job runs the script.
- A citation of a completed taskwarrior task resolves only against the archived `~/.task`.
- The CLI and the server must move to skift v0.5.3, which the plugin's hooks need.

Related: [ADR 0062](0062-sync-taskwarrior-with-a-periodic-launchagent.md) set up the taskwarrior sync this retires.
