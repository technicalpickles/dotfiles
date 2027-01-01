---
extends: opening-a-pr
when: Opening a GitHub pull request in a session that has the git plugin's pull-request skill.
---

# Opening a PR, through git:pull-request

`git:pull-request` owns PR text: the title, the body and the draft file it keeps under `.scratch/pr-bodies/`. The bundled playbook's other rules stand: the worktree, `/deslop`, stopping agents, stacking and the cloud-session fallback.

- **Replace** "Title: `type(scope): subject`" Invoke `git:pull-request` through the Skill tool and follow it for the title and body. Its order wins. The repo's PR template or CONTRIBUTING comes first. When there's none, take the title from the repo's recent merged PRs, and use `type(scope): subject` if they show no pattern. The body follows the skill's default structure. Don't add the bundled `## Why` / `## Blast Radius` headings on top.
- **In** "Rebase into small, landable commits." Tidy commits only on a branch that has never been pushed. Once a branch is on the remote, merge the default branch in and commit on top. Never rebase or force-push it.
- **In** "Open PRs ready" Pass `--draft` only when the user asked for a draft in this session. Being asked to open a PR means open it ready.
