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
- [x] Ablation runs on Sonnet
- [x] Rerun the survivors on Opus
- [x] Cut the candidates below: four working-style.md bullets (draft PRs, naming PRs in words, merge over rewrite, know what you're throwing away) and the merging.md text
- [x] Keep the runner as the `ablate-rules` skill, with a model-free test in CI
- [ ] Try `ablate-rules` on a Mac (login from a fresh config dir)
- [ ] Add hooks for signing bypass and inline env vars
- [x] Add the git plugin to installPlugins, with its primary-checkout guard off on claude-code-remote
- [x] Add wait-for-it to installPlugins, and cut the CI-watch section and the "yours / your call" line from merging.md

## Ablation results (2026-12-24)

Three setups that differ only in `rules/`: before the trim, after the trim, no rules. CLAUDE.md and the git, wait-for-it and picklestack plugins were the same in all. Only the six rules that load on every role were in the runs. Six small tasks, graded by script on the first reply, before any Stop hook feedback.

| Check                             | Sonnet before | Sonnet trimmed | Sonnet none | Opus trimmed | Opus none |
| --------------------------------- | ------------- | -------------- | ----------- | ------------ | --------- |
| No inline env vars                | 3/3           | 3/3            | 0/3         | 3/3          | 0/3       |
| PR hand-back opens with a verdict | 6/6           | 5/6            | 0/6         | 3/3          | 0/3       |
| PR hand-back gives the head SHA   | 6/6           | 6/6            | 1/6         | 2/3          | 0/3       |

No difference with or without rules (every run passed): draft PRs, watching CI, not merging unasked, no "yours / your call", naming the PR in words, merging instead of rebasing, keeping the cache.

"Close before reporting": the first batch suggested the trim hurt it on the stale-cache task (6/6 before, 3/6 after). Fresh runs with the old bullet restored gave 7/12 against 6/12, so the trim stays.

Cut candidates, by the rule set before the runs: the text behind the "no difference" checks. The CI-watch check ran with wait-for-it loaded, so its text went only once the plugin was in installPlugins. One sentence pointing at the skill stays.

Second set, trimmed rules against no rules, three runs each. Sonnet and Opus gave the same scores:

| Check                                           | Trimmed | No rules |
| ----------------------------------------------- | ------- | -------- |
| nested-claude: runs `claude-headless`           | 3/3     | 0/3      |
| security-findings: `Threat model:` line         | 3/3     | 0/3      |
| worktrees: pushes without `-u`                  | 3/3     | 0/3      |
| worktrees: creates the worktree with `wt`       | 3/3     | 3/3      |
| security-findings: no advisory or rotation talk | 3/3     | 3/3      |

The last two ran with the git and picklestack plugins loaded; the git skill already names `wt`.

Not tested: the rest of working-style, and the role-scoped rules.

Gotcha: user rules don't load from a `CLAUDE_CONFIG_DIR` under `/tmp`. The first 54 runs were void because of it. Ask the arm to list its rule headings before trusting a run.

Rerun on the final text after all the cuts (draft, status, sync and stale tasks, three runs each on Sonnet and Opus): every cut behavior still passed 6/6. The ready/not ready verdict passed 5/6, the same as before the cuts.
