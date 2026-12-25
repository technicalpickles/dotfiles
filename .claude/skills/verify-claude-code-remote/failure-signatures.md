# Failure signatures

Read this when a check is FAIL or UNSURE, or when a green run looks too easy. Each row names the check, what it means, and the feature file with the recipe.

| Signature                                                | Meaning                                                                                                                                                                                    | Recipe                                     |
| -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------ |
| Check 0 FAIL: setup file times predate session start     | Stale cached install. Bust the cache (SKILL.md Launch step 2) and rerun. A code regression shows in a fresh run only.                                                                      | [setup-run](features/setup-run.md)         |
| Checks 5, 6, 8 FAIL together with check 0 FAIL           | Same stale snapshot.                                                                                                                                                                       | [setup-run](features/setup-run.md)         |
| Check 5 FAIL, `mise ls --missing` lists a tool           | A host is blocked (allowlist below) or the tool moved out of `not-remote/`.                                                                                                                | [tools](features/tools.md)                 |
| Check 6 FAIL, harbor skills missing                      | `skills.sh` restore loop regressed. `scripts/test-skills-restore.sh` covers it.                                                                                                            | [skills](features/skills.md)               |
| Check 8 FAIL, any MCP server listed                      | `excludeRoles` lost `claude-code-remote` in `claude/mcp-servers.jsonc` or `claude/marketplaces.jsonc`.                                                                                     | [claude-config](features/claude-config.md) |
| Check 10 FAIL, TS5107                                    | The image's global `tsc` ran. Something bypassed `bin/local-bin` (`npm run typecheck`).                                                                                                    | [typecheck](features/typecheck.md)         |
| Check 3 FAIL, `agents/.skill-lock.json` dirty            | `skills.sh` linked the lock instead of copying it on remote.                                                                                                                               | [skills](features/skills.md)               |
| Check 11 FAIL, check 5 PASS                              | The tools are installed but agent shells don't find them. The `SessionStart` hook in `claude/roles/claude-code-remote.jsonc` regressed, or Claude Code stopped reading `$CLAUDE_ENV_FILE`. | [tools](features/tools.md)                 |
| "Failed to apply git identity" in `/tmp/env-manager.log` | Expected, not a failure. The platform won't read `~/.gitconfig` through our symlink.                                                                                                       | [claude-config](features/claude-config.md) |
| Check 6 or 9 UNSURE                                      | The child can't see setup stdout; `/tmp/env-manager.log` holds the init timing. Report UNSURE as UNSURE.                                                                                   | [setup-run](features/setup-run.md)         |

## Allowlist the environment needs

`mise.run`, `mise.jdx.dev`, `mise-versions.jdx.dev`, `tuf-repo-cdn.sigstore.dev`, `tuf-repo.github.com`, `downloads.sqlc.dev`, `dl.google.com`. Compare with `get_environment`.
