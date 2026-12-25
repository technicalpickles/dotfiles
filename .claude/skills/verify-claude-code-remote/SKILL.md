---
name: verify-claude-code-remote
description: Verify the claude-code-remote cloud environment for this repo (the "Dotfiles" environment) by starting a fresh cloud session that runs the setup script, then reading its checks. Use after changing install.sh, skills.sh, miseconfig.sh, config/mise/**, claude/**, or the environment's setup script, or before saying the cloud setup works.
---

# Verify the cloud environment

The target is a fresh `claude-code-remote` microVM (Firecracker): the environment's setup script runs `install.sh --yes --role claude-code-remote`, then a session starts in the checkout. This session can't run that, so start a child session and read its report, all through the `mcp__claude-code-remote__*` tools.

For any other environment (Steading, a new one), use the user-level `verify-cloud-environment` skill; this one stays the Dotfiles procedure.

Controlling the environment (allowlist, setup script), session tools and the docs to read: [references/runtime.md](references/runtime.md). Read it before editing the environment or when a network call is refused.

Environment: `Dotfiles`, `env_0171dPgSqeMPNa5kmRtXVJhw`. Source: `https://github.com/technicalpickles/dotfiles` (`create_session` takes one source, so skift and almanac are out of scope).

## Launch

1. **Pick the revision.** Merged code runs as-is. An unmerged branch is pushed first and passed as `source_revision` by exact name.
2. **Bust the setup cache** when install code changed, or anything `install.sh` generates from (`claude/roles/`, `claude/stacks/`, the marketplaces). Only symlinked files are current without it. The environment docs say setup results are cached; that the key is the script text is inferred from round 4. Call `update_environment` with the script from `get_environment` and a new first line `# cache-bust: <UTC ISO8601>` (`script_change: "replaces the existing setup script"`). The user approves a card.
3. **Start the child.** `create_session` with the environment id, the source, optional `source_revision`, `title: "Validate dotfiles cloud setup (<tag>)"`, and `prompt` = [validation-prompt.md](validation-prompt.md) with the revision and tag filled in. Keep the `session_id`.

## Doctor

Run when anything looks off. `get_environment` shows the script, its cache-bust line and the allowed hosts. `get_session <id>` shows `status_bucket`, `current_branches` (did `source_revision` take?) and `post_turn_summary.status_detail`.

## Drive

1. Check `get_session` until `status_bucket` leaves `working`. A run takes 1 to 2 minutes; do other work meanwhile.
2. Read the verdict with `list_events` (`kinds: ["result"]`, `limit: 100`). The report is `result.result`.
3. All checks PASS with check 0 PASS: done. Any FAIL or UNSURE: read [failure-signatures.md](failure-signatures.md), then the feature file it names ([map](features/README.md)).

## Evidence

Save the child's full `result.result`, session id, environment id, tested revision and cache-bust line to `runs/<UTC timestamp>-<tag>.md` (gitignored, survives cleanup). The proof is the child's per-check evidence lines. Report skipped and UNSURE checks as such.

## Cleanup

`archive_session` on each child you started. The environment and its cache-bust edit stay.
