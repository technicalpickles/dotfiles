---
extends:
when: Writing a plan, design doc, goal brief for an unattended run, or brainstorm that should outlive the session.
---

# Write a doc

Docs that outlive a session get copied. The next agent greps for the nearest example and repeats its shape, so the first doc in a repo sets the format for the rest. This playbook sets that shape on purpose.

1. **Decide whether to write one.** Write a doc when the work spans sessions, spans several PRs, or will be handed to an unattended run. Skip it for one or two files with an obvious approach, say so, and stop. Handoffs belong to the pause playbook, not here.
2. **Find where this repo keeps them.** Never invent a new top-level folder, and never write into a folder named for a tool you are retiring. First match wins:
   1. A rule or doc in the repo that names a location (`CLAUDE.md`, `.claude/rules/`, an `ADR` or `docs/` README).
   2. A folder of the same genre that already has files in it (`docs/plans/`, `doc/adr/`, `projects/<name>/plans/`).
   3. `docs/<genre>/` at the repo root, where genre is `plans`, `design`, or `brainstorming`.
3. **Pick the genre.** One doc, one genre. If it is two, write two.
   - **Goal brief.** The prompt for an unattended run. Skeleton below.
   - **Plan.** Ordered steps an owner runs box by box: merge order, landing order, cutover runbook, multi-PR stack. Opens with what changes and the dependency order, then one section per step, each with its own check.
   - **Design doc.** A decision and its reasons: goal, options considered, what was chosen, what is deferred.
   - **Brainstorm.** Exploration with no commitment. Free-form, but opens with the question being explored.
4. **Name and head it the same way every time.**
   - File: `YYYY-MM-DD-<slug>.md`, date being the day it is first written. A goal brief ends in `-goal.md`.
   - First line: `# <title>`. Second block: `**Status:** <draft|proposed|in progress|implemented|abandoned>, <date>.` plus any tracker id (`**Bean:** gt-xxxx`, a ticket key) on its own line.
   - One topic, one file. Revise it in place instead of writing a sibling, and update the Status line when the state changes. Git is the changelog, so no correction notes stacked on top.
5. **Write from facts.** Dated, measured, or checked claims carry their date or their source. Anything inferred is labeled so. A claim about a running service, a PR, or CI gets a `Last verified: <date>` line with the SHA or number.
6. **Check it stands alone.** A reader with only this file and the repo should be able to act on it. Pointers go to paths, not to "the earlier discussion".

## Goal brief skeleton

A goal brief is read by an agent with no prior context and nobody to ask. When the repo has a skeleton or a check script for briefs, start from it and ignore the list below. Otherwise the required sections, in order, are:

- **Preamble.** Run mode (attended or unattended), where it runs, and the deadline.
- **Goal**, then **Why** with measured numbers, then the tracker item to update with `Last verified` lines.
- **Context (read first).** The files to read and what each is for.
- **Already true (<date>).** Dated facts the run may rely on.
- **Branches** and **Where things run.** What this run owns, what other runs own, and what must not be touched.
- **Work, in order.** Units that each end in their check before the next starts, with what each depends on.
- **Stop rules.** A strike limit, a wall-clock ceiling, and what gets cleaned up at exit.
- **Done when.** A checkable list.
- **Bounds.** May, may not, and left for the human.
- **`/goal prompt`.** A closing code block with a one-sentence goal that names its stop condition, the goal file and the order to read the context files, the playbooks to run under, and the hard rules.

Optional: progress updates (a channel the run may post to), spike draft PRs.
