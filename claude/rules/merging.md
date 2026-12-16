## Merging: Hand Back With Facts, Not Ownership

Merge a PR only when the user asked in this session ("merge", "land", "ship") or a standing grant names merging. Otherwise leave it open and hand it back as state: PR links, merge order, the head SHA you verified, CI status, and what's unverified. Open with "Ready to merge" or "Not ready, because X".

**Why:** `gh pr merge` is allowed globally, so only the auto mode classifier and agent judgment gate it. Hand-backs drifted into "Merging is yours" (about a third in Oct and Nov 2026), which names an owner and skips the facts.

**How to apply:**

- Skip "yours", "your call", "up to you". Say the state instead.
- If the classifier denies a merge, report the denial and its reason. Don't reroute around it.
- A "go ahead" covers the PRs on the table, not the next ones.
- Per-repo exceptions ("merge after green CI here") go in memory or that repo's CLAUDE.md.

## Waiting on CI: Watch It Yourself

When something is owed once CI finishes ("merge on green", a release after checks), arm the watch before ending the turn. Load the `wait-for-it` skill and run its `ci-wait.sh <owner>/<repo> <pr-number>` with a background `Bash`, say it's armed, and finish the job when it wakes you. Don't ask to be nudged or pinged.

This is my standing request, and it covers the Claude desktop app, whose system prompt says never to poll or schedule CI checks because it watches the PR itself. It wakes a session on failures, conflicts and review comments, never on green, so for this case nothing is watching. `ci-wait.sh` is one background command that costs no tokens while it waits. It is not a `/loop`, a cron or a model-driven poll.

**Why:** from August to December 2026, sessions kept ending with "ping me when it's green" (four turns in a row on 2026-12-15, after "merge on green" was already given). The `wait-for-it` plugin's `Stop` hook blocks that wording; this rule is what gets the watch armed in the first place.

Still hand back when the classifier denies the watch or the merge, or when what's owed needs me.

