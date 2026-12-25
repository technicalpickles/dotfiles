# 79. Cloud environment verification is a user-level skill

Date: 2026-12-20

## Status

Accepted

## Context

[ADR 0077](0077-cloud-environment-settings-live-outside-git.md) made a child session the proof that a cloud environment works, and put the procedure in `.claude/skills/verify-claude-code-remote`. That skill is project-level, so it loads only in dotfiles sessions, and it is hardcoded to the Dotfiles environment and one source. Building the Steading environment (skift, almanac, brined-almanac on the dotfiles base) happened in sessions where it was not loaded. The cost was two stale-cache rounds, hand-written check prompts, no saved run evidence, and an allowlist that nothing compared with what the repos named.

## Decision

`claude/skills/verify-cloud-environment` is a user-level skill that `claudeconfig.sh` links into `~/.claude/skills`, so it loads in every project. It takes the environment, source and revision as inputs. Two checks are scripts, not prose, and `scripts/test-verify-cloud-environment.sh` runs both against the mistakes that cost rounds:

- `check-fresh.sh` (child side) fails when the platform's log says it reused a build and skipped the setup script.
- `check-hosts.sh` (parent side) fails when a checkout's `.claude/cloud/hosts.txt` names a host the environment does not allow.

Repo-specific checks live in the repo's `.claude/cloud/verify.md`, read by the skill. `verify-claude-code-remote` stays for the Dotfiles environment and points here.

## Consequences

### Positive

- A stale build or an allowlist gap fails by construction, with the host or the timestamps in the message.
- The skill is where agents are, in any repo.

### Negative

- A child session can use the skill only once this change is on dotfiles' default branch, because setup clones the default branch.
- `check-fresh.sh` reads a VM resumed from a snapshot as stale, so it runs only in a child.
- Hosts that setup scripts reach but no `hosts.txt` names, such as `mise.run`, are noted and never checked.
