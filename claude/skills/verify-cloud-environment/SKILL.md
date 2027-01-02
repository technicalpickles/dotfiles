---
name: verify-cloud-environment
description: Create, edit or verify any of my Claude Code cloud environments. Use when asked for a new environment, when changing a setup script, allowlist, variables or a repo's .claude/cloud/ files, and before saying a cloud setup works.
---

# Cloud environments

## Creating an environment

- **Repositories.** The dotfiles base (`dotfiles` and both pickled plugin repos) plus the repos the environment is for, all with push access. Name them in `create_environment`'s `repositories`.
- **Attaching them.** A session may start with fewer than that list (`create_session` takes one). Set `DOTPICKLES_SESSION_REPOS` (owner/repo words) in the environment's variables; `bin/claude-cloud-repos-hook` has each session `add_repo` what it started without.
- **The setup script** installs files. Cloning there does not give a session a repo: no push, no private repos.
- **Each repo's own setup** goes in its `.claude/cloud/`.

## Verify

Inputs: the environment id (`list_environments`), one source repo and revision (`create_session` takes one), and the checks to run. The environment's settings live in the account, not in git, so a change that passes CI can still fail in the cloud (ADR 0077). Only a fresh child session shows what a new session gets. A script run in your own session proves nothing about a fresh build.

Runtime facts (allowlist, setup script rules, session tools): the `verify-claude-code-remote` skill's `references/runtime.md` in the dotfiles repo, and `read_documentation`.

## What each repo owns

A repo keeps its cloud setup in `.claude/cloud/`: `setup.sh` (what its checkout needs), `hosts.txt` (hosts it reaches beyond the platform defaults), `session-start.sh` where it needs one. An optional `.claude/cloud/verify.md` lists checks only that repo can state ("the store suite passes with no Docker Hub pull"). Read it when present and add its checks to the prompt.

## Before you launch

1. **Allowlist drift.** Write `get_environment`'s allowed hosts to a file, then run `scripts/check-hosts.sh <hosts-file> <checkout>...` over every checkout the environment serves. It fails naming the repo and host. Fix with `update_environment` (`add_allowed_hosts`) before spending a session.
2. **Pick the revision.** Merged code runs as-is. An unmerged branch is pushed first and passed as `source_revision` by exact name. Until a repo's `.claude/cloud/` reaches the default branch, a session started from `main` gets only the base setup.
3. **Bust the cache**, every time. Setup results are cached; the key is the script text (inferred). A hook (`bin/claude-cloud-verify-hook`) denies a verification launch that has no bust since the last one. Change the first line to `# cache-bust: <UTC ISO8601>` through `update_environment` (`script_change: "replaces the existing setup script"`). Edit only the session's own environment, see below.

## Launch and read

`create_session` with the environment id, source, `source_revision`, a `title`, and a prompt that is read-only (no commits, no pushes, no other sessions) and asks for PASS/FAIL/UNSURE with the printed evidence per check. Always include:

- **Fresh build.** Run `~/.claude/skills/verify-cloud-environment/scripts/check-fresh.sh`. PASS only. FAIL means a reused build: bust the cache, rerun, and discard every other result from that run. It needs a child, which is always a new VM. A VM resumed from a snapshot reads as stale, so never run it in your own session.
- **Clean tree.** `git status --porcelain` empty before and after the other checks.
- **Tools.** `mise ls --missing` empty.
- **No refusals.** No `[agent-proxy]` or `setup:` lines in anything it ran.
- **Repositories attached.** The child's GitHub scope lists every repo in `DOTPICKLES_SESSION_REPOS`. A checkout on disk doesn't count. Test the way it will be used: start from one repo and let the session attach the rest.
- The base: `~/.claude/CLAUDE.md` and `~/.claude/rules` exist if the environment builds on dotfiles.

Poll `get_session` until `status_bucket` leaves `working`, then `list_events` with `kinds: ["result"]`, `limit: 100`. Read the per-check evidence, not only the summary line. Save the full result, session id, environment id, revision and cache-bust line to a run file in the repo you are working in, gitignored.

## Editing an environment other than this session's

`update_environment` and the setup-script view of `get_environment` work only on the environment the session runs in. To edit another one, `create_session` on it with a prompt that calls `update_environment` with the exact change, and tell the user to approve the card in that session. The helper edits and stops: it starts no other session. Read the result back with `get_environment <id>`.

## Cleanup

`archive_session` each child and helper you started. The environment and its cache-bust line stay.
