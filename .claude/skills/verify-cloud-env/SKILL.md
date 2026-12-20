---
name: verify-cloud-env
description: Verify the claude-code-remote cloud environment for this repo (the "Dotfiles" environment) by starting a fresh cloud session that runs the setup script, then reading its checks. Use after changing install.sh, skills.sh, miseconfig.sh, config/mise/**, claude/**, or the environment's setup script, or before saying the cloud setup works.
---

# Verify the cloud environment

The target is a fresh `claude-code-remote` microVM (Firecracker; `uname -r` shows `-fc-`): the environment's setup script runs `install.sh --yes --role claude-code-remote`, then a session starts in the checkout. You can't run that here. You start a child session and read what it reports. Everything is driven with the `mcp__claude-code-remote__*` tools.

- Environment: `Dotfiles`, `env_0171dPgSqeMPNa5kmRtXVJhw` (personal, limited network). Confirm with `list_environments` if `get_environment` 404s.
- Source: `https://github.com/technicalpickles/dotfiles`. `create_session` takes one source only, so the skift and almanac checkouts can't be verified this way.
- Feature map: [features/README.md](features/README.md). Read the matching file before judging a check.

## Launch

1. **Decide what to test.** Merged code: no `source_revision`. An unmerged branch: push it, then pass `source_revision: <branch>`. The branch must be on the remote by exact name.
2. **Bust the setup cache when install code changed.** The setup script's result is cached (the environment docs say so; that the key is the script text is inferred from round 4, not documented), so a session can reuse an old install even though the checkout is current (round 3 did exactly this). Edit the timestamp comment on the first line via `update_environment` (`setup_script`, `script_change: "replaces the existing setup script"`, send `get_environment`'s script with a new `# cache-bust: <UTC ISO8601>` line). It shows an approval card each time. Skip the edit only when check 0 below is how you want to find out.
3. **Start the session.** `create_session` with `environment_id`, `source_url`, optional `source_revision`, `title: "Validate dotfiles cloud setup (<tag>)"`, and `prompt` = the contents of [validation-prompt.md](validation-prompt.md) (fill the `<branch>` and `<tag>` markers). Keep the returned `session_id`.

## Doctor

Read-only, run first when a result looks odd:

- `get_environment` (no id): setup script text and its cache-bust line, the allowed hosts, `has_setup_script`. The allowlist must include `mise.run`, `mise.jdx.dev`, `mise-versions.jdx.dev`, `tuf-repo-cdn.sigstore.dev`, `tuf-repo.github.com`, `downloads.sqlc.dev`, `dl.google.com`.
- `get_session <id>`: `status_bucket` (`working`, `completed`, `failed`), `connection_status`, `current_branches` (confirms `source_revision` took), `post_turn_summary.status_detail` (a one-line verdict).

## Drive

1. Poll `get_session` until `status_bucket` is not `working`. A normal run is about 1 to 2 minutes (setup is about 50s). Don't sleep-poll in a tight loop; check when other work is done.
2. Read the verdict: `list_events` with `session_id`, `kinds: ["result"]`, `limit: 100`. The report is in `result.result`. Ignore the rest of the event, it is runtime telemetry.
3. Judge it with the table below, and the feature file for any non-PASS check.

| Signature                                            | Meaning                                                                                                   |
| ---------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| Check 0 FAIL: setup file times predate session start | Stale cached install. Bust the cache (Launch step 2) and rerun. Not a code regression.                    |
| Checks 5, 6, 8 FAIL together with check 0 FAIL       | Same: stale snapshot.                                                                                     |
| Check 5 FAIL, `mise ls --missing` lists a tool       | A host is blocked (see Doctor allowlist) or a tool moved out of `not-remote/`.                            |
| Check 6 FAIL, harbor skills missing                  | `skills.sh` restore loop regression. `scripts/test-skills-restore.sh` should have caught it.              |
| Check 8 FAIL, any MCP server listed                  | `excludeRoles` lost `claude-code-remote` in `claude/mcp-servers.jsonc` or `claude/marketplaces.jsonc`.    |
| Check 10 FAIL, TS5107                                | The global `tsc` ran. Something bypassed `bin/local-bin` (`npm run typecheck`).                           |
| Check 3 FAIL, `agents/.skill-lock.json` dirty        | `skills.sh` linked the lock instead of copying it on remote.                                              |
| Check 6 or 9 UNSURE                                  | The child can't see setup stdout. `/tmp/env-manager.log` has the init timing. UNSURE is not PASS. Say so. |

## Evidence

Save the child's full `result.result` text, plus the session id, environment id, tested revision and the setup script's cache-bust line, to `.claude/skills/verify-cloud-env/runs/<UTC timestamp>-<tag>.md` (gitignored). A proof is the child's per-check evidence lines, not its summary table. If the child reports a check as skipped or UNSURE, say that in your report. Don't call it verified through a different path.

Good proofs run the real path (the actual setup script on a fresh microVM), and the checks read real state (file times, `mise ls`, `claude mcp list`), never the child's own claim.

## Cleanup

`archive_session <child id>` for each session you started. Never archive sessions you didn't create. The environment, and the cache-bust edit, stay. The `runs/` evidence stays.

## Helpers

None. Everything is a tool call. [validation-prompt.md](validation-prompt.md) is the prompt template, and its numbered checks match the table above.
