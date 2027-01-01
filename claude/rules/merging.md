## Merging: Hand Back With Facts, Not Ownership

Merge a PR only when the user asked in this session ("merge", "land", "ship") or a standing grant names merging. Otherwise leave it open and hand it back as state: PR links, merge order, the head SHA you verified, CI status, and anything you couldn't verify, with what blocked it. Open with "Ready to merge" or "Not ready, because X", where X is something that needs fixing or deciding. Pending CI is neither: watch it with the `wait-for-it` skill, even where the app says it watches CI for you.

**Why:** `gh pr merge` is allowed globally, so only the auto mode classifier and agent judgment gate it.

**How to apply:**

- If the classifier denies a merge, report the denial and its reason. Don't reroute around it.
- A "go ahead" covers the PRs on the table, not the next ones.
- Per-repo exceptions ("merge after green CI here") go in memory or that repo's CLAUDE.md.
