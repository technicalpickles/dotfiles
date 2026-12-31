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

| Action                                     | Who                                                     | Enforced by                |
| ------------------------------------------ | ------------------------------------------------------- | -------------------------- |
| Push to `main`, or merge into it           | Me, as the repository's admin, and agents running as me | `main-admins-only` ruleset |
| Force-push or delete `main`                | Nobody                                                  | Branch protection          |
| Push any other branch, open a pull request | Anything with write access                              | Nothing                    |
| Tag or release                             | Anything with write access. Neither sets anything off.  | Nothing                    |

The workflows use no secrets, and their GitHub token is read-only, so a pull request's code can't use it to change anything here.

## Changing `main`

I push straight to it, or merge a pull request with the admin bypass (the box on the web, or this):

```bash
gh pr merge --admin --merge <number>
```

The bypass skips `Lint and Type Check` too. For a push, CI only runs afterwards. For a pull request, check that it's green before merging.

Auto-merge doesn't work here, Renovate's included.

## Known gaps

- An agent running as me on one of my machines has my access, bypass included. This only holds back agents with an account of their own.
- Anything with write access can push to an open pull request's branch, and the bypass doesn't check who did. Look at what you're merging, and add `--match-head-commit <sha>` to merge only the commit you read.

## Checking the settings

```bash
gh api repos/technicalpickles/dotfiles/rulesets --jq '.[] | "\(.name) \(.enforcement)"'
gh api repos/technicalpickles/dotfiles/actions/permissions/workflow --jq .default_workflow_permissions
```

Expect `main-admins-only active`, then `read`. If the ruleset is missing or disabled, anything with write access can merge once `Lint and Type Check` passes. The command that makes it is in [brinestead's runbook](https://github.com/technicalpickles/brinestead/blob/main/docs/runbooks/mill-runner.md#moving-to-owner-approved), where it's the temporary lock. Here it stays.
