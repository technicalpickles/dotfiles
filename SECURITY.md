# Security

Who can merge into `main` here, what a merge reaches, and what's still open.

## Reporting

Open an issue. These are my personal dotfiles, so there's no private reporting process. Don't paste real credentials.

## What we're guarding against

An automated agent with write access to this repository that goes wrong (a mistake, a bad instruction, something it read and believed) shouldn't be able to change `main` on its own.

This isn't built to stop someone deliberately steering that agent. The known gaps are listed below.

## What a merge reaches

Nothing here is published, and there are no tags or releases that set anything off. No workflow deploys, and no webhook or scheduled job pulls `main` (checked 2026-12-27). But these machines run what's on `main`:

| Where                   | When it picks up `main`                                                                                                                                                                                                |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| My Macs                 | At the next `git pull` in the main checkout, by me or an agent. `~/.pickles`, the shell config and `~/.claude/rules` are links into it, so those change right away. The rest waits for `install.sh` or its own script. |
| Claude's cloud sessions | When an environment's setup next runs, because it clones `main`                                                                                                                                                        |
| VMs and their images    | When one is built, because the build clones `main` and runs `install.sh`                                                                                                                                               |

So a bad merge can end up running as me. It also changes the rules and permissions Claude works under, so read a change to `claude/`, `bin/`, `LaunchAgents/` or an install script with that in mind.

## Who can do what

| Action                                     | Who                                                                   | Enforced by                                      |
| ------------------------------------------ | --------------------------------------------------------------------- | ------------------------------------------------ |
| Push to `main`                             | Me, as the repository's admin, and agents running as me               | `main-owner-approved` ruleset                    |
| Merge a pull request                       | Anything with write access, once it has `owner-approved` and is green | `main-owner-approved` ruleset, branch protection |
| Post `owner-approved`                      | GitHub Actions, from the workflow on `main`                           | `main-owner-approved` ruleset                    |
| Force-push or delete `main`                | Nobody                                                                | Branch protection                                |
| Push any other branch, open a pull request | Anything with write access                                            | Nothing                                          |
| Tag or release                             | Anything with write access. Neither sets anything off.                | Nothing                                          |

None of the ruleset rows hold until the ruleset is active. [Checking the settings](#checking-the-settings) shows whether it is.

The workflows use no secrets. A workflow's GitHub token is read-only unless the workflow asks for more, and only `owner-approved.yml` does.

## Changing `main`

I push straight to it, and so do agents running as me. The ruleset lets an admin past, and CI only runs afterwards. Everyone else, mill and Renovate included, needs a pull request I approved.

mill's pull requests land by themselves after that. [`mill-land`](https://github.com/technicalpickles/brinestead/blob/main/docs/runbooks/mill-runner.md#landing-what-i-approved) merges them with mill's own GitHub App, so nobody has to be at the Mac.

## Getting a pull request merged

`main` needs a commit status named `owner-approved`. [`owner-approved.yml`](.github/workflows/owner-approved.yml) posts it on a pull request's latest commit when I've said yes in one of two ways:

- **My own pull request:** I turned on auto-merge, and I pushed the latest commit.
- **Anyone else's:** I approved that exact commit.

"I" is the account that owns the repository, which includes agents and tokens that act as me. Anything else leaves the status pending, and the status says what it's waiting for. A new push needs a new status, so an approval never covers a commit that came after it. Changing the base branch or reopening the pull request also means saying yes again.

So the usual way to merge my own is:

```bash
gh pr merge --auto --merge <number>
```

If someone else pushes to my pull request, I can't approve it, because GitHub doesn't let authors do that. I push on top once I've read their commit, or use the bypass.

To approve someone else's from the command line, name the commit. `gh pr review --approve` takes whatever is newest.

```bash
gh api repos/technicalpickles/dotfiles/pulls/<number>/reviews -f event=APPROVE -f commit_id=<sha you reviewed>
```

Renovate's pull requests count as someone else's, so its automerge waits for an approval too.

How the workflow stays out of a pull request's reach:

- `owner-approved-trigger.yml` runs from the pull request, with no permissions, and does nothing. `owner-approved.yml` runs when it finishes, always from `main`. It never checks out or runs the pull request's code.
- It reads who pushed from GitHub's activity log, not from the commit, where anyone can write any name.
- Changing either file takes the Workflows permission, which an agent's GitHub App shouldn't have. The script is in [brinestead](https://github.com/technicalpickles/brinestead/tree/main/.github/owner-approved), at the commit `owner-approved.yml` pins, so changing which one runs is a change to that file.

## Known gaps

- An agent running as me on one of my machines has my access, bypass included. This only holds back agents with an account of their own.
- Anything with write access can push to an open pull request's branch. That takes `owner-approved` away, but the bypass doesn't check it. Look at what you're merging.
- Once a pull request has `owner-approved` and green CI, anything with write access can do the merge, and can change the title or the commit message when it does. It can't change the code.
- If I push on top of someone else's commit in my own pull request, `owner-approved` covers their commit too.
- If `owner-approved.yml` doesn't run, the last status stays, and it can't run if GitHub can't load the shared workflow (brinestead renamed or made private, say). After turning auto-merge off, check that `owner-approved` went back to pending.

## Checking the settings

Expect `main-owner-approved active`, then `read`. If the ruleset is missing or disabled, anything with write access can merge once `Lint and Type Check` passes. If a ruleset that restricts updates to `main` is active too, only the admin bypass can merge, whatever `owner-approved` says.

```bash
gh api repos/technicalpickles/dotfiles/rulesets --jq '.[] | "\(.name) \(.enforcement)"'
gh api repos/technicalpickles/dotfiles/actions/permissions/workflow --jq .default_workflow_permissions
```

The ruleset is in [`.github/rulesets/main-owner-approved.json`](.github/rulesets/main-owner-approved.json). GitHub doesn't read that file, so after changing it, an admin has to apply it:

```bash
id=$(gh api repos/technicalpickles/dotfiles/rulesets --jq '.[] | select(.name == "main-owner-approved") | .id')
gh api -X PUT "repos/technicalpickles/dotfiles/rulesets/$id" --input .github/rulesets/main-owner-approved.json
```
