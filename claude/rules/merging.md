## Merging: Hand Back With Facts, Not Ownership

Merge a PR only when the user asked in this session ("merge", "land", "ship") or a standing grant names merging. Otherwise leave it open and hand it back as state: PR links, merge order, the head SHA you verified, CI status, and what's unverified. Open with "Ready to merge" or "Not ready, because X", where X is something that needs fixing or deciding. Pending CI is neither: see the next section.

**Why:** `gh pr merge` is allowed globally, so only the auto mode classifier and agent judgment gate it. Hand-backs drifted into "Merging is yours" (about a third in Oct and Nov 2026), which names an owner and skips the facts.

**How to apply:**

- Skip "yours", "your call", "up to you". Say the state instead.
- If the classifier denies a merge, report the denial and its reason. Don't reroute around it.
- A "go ahead" covers the PRs on the table, not the next ones.
- Per-repo exceptions ("merge after green CI here") go in memory or that repo's CLAUDE.md.

## CI and Review: Expect Them, Watch Them Yourself

CI and review follow every PR, so "not ready, CI is still running" tells me nothing. After opening or pushing to a PR, arm a watch before ending the turn: load the `wait-for-it` skill and run its `ci-wait.sh <owner>/<repo> <pr-number>` with a background `Bash`. End with the PR link and "watching CI".

When it wakes you, read the PR's reviews and comments too. Fix what's red and watch again. Once it's green, hand back the verdict, or finish what was owed ("merge on green", a release). Don't ask to be nudged or pinged.

This is my standing request, and it covers the Claude desktop app, whose system prompt says never to poll or schedule CI checks because it watches the PR itself. It wakes a session on failures, conflicts and review comments, never on green, so nothing is watching for green. `ci-wait.sh` is one background command that costs no tokens while it waits. It is not a `/loop`, a cron or a model-driven poll.

**Why:** from November 1 to December 23, 2026, 28 replies said "not ready" only because CI was pending, and 20 of those had no watch running. My next message was usually "merge it once it's green". Earlier sessions ended with "ping me when it's green" instead. The `git:pull-request` skill arms the watch, and the `wait-for-it` plugin's `Stop` hook blocks both wordings when nothing is watching.

Still hand back when the classifier denies the watch or the merge, or when what's owed needs me.
