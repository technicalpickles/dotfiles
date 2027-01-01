# bin/

Scripts and utilities, most used by other scripts, hooks and LaunchAgents. This is an index. Each script's header comment or `--help` has its flags, env vars and details, so read that before changing or running one.

## General Utilities

- `bin/local-bin`: runs a devDependency (`tsc`, `prettier`) from `node_modules`, running `npm ci` first when it is missing. The one way to call them: a bare `tsc` resolves to a global copy of another version. `npm run typecheck` and `bin/prettier` go through it
- `bin/prettier`: this repo's prettier (via `bin/local-bin`) with its ignore and config paths
- `bin/adr`: adr-tools wrapper, `bin/adr new "title"` only. `list` and `update` are refused: adr-tools crashes on both, and `update` renames ADR files first. Use `ls doc/adr`
- `bin/shell`: shell-related helper
- `bin/renovate`: Renovate CLI under Node 24 via `mise exec`, since Renovate 44 needs `^24.11` and mise otherwise uses the cwd's node pin (this repo pins 22). `bin/renovate-config-validator` is a symlink to it
- `bin/qmd`: qmd semantic-search CLI under a pinned Node via `mise exec`; works under launchd. Used by the qmd-refresh and qmd-mcp LaunchAgents (the MCP server is `http://localhost:18181/mcp`)
- `bin/cbm-reindex`: hourly codebase-memory-mcp reindex of each repo's default checkout (LaunchAgent `com.technicalpickles.cbm-reindex`)
- `bin/cbm-sweep`: by-hand overnight diagnostic index of the same corpus, with per-repo timeouts and failure captures. Run outside the sandbox
- `bin/cbm-sweep-report`: summarize a `cbm-sweep` run
- `bin/herdr-lab`: an isolated herdr-app window and core for trying mods, layouts and core config without touching the real window (`up --local`, `do`, `shot`, `log-scan`, `check <mod dir>`). Needs the sandbox off. `bin/herdr-lab-core-config` gives the lab core its own `config.toml`; `bin/herdr-lab-seed` fills it with fake agents. Skill: `.claude/skills/verify-herdr-behavior` (pickleton's `verify-pickleton-herdr-behavior` builds on it)
- `bin/safari-reading-list`: export Safari's Reading List (needs Full Disk Access for the terminal)
- `bin/task-sync-status`: last result of the `com.technicalpickles.task-sync` LaunchAgent
- `bin/slacrawl-sync`: archive Slack Desktop's cached messages with slacrawl, skipping when nothing changed (LaunchAgent `com.technicalpickles.slacrawl-sync`, twice a day)
- `bin/dotfiles-doctor`: read-only health check (role, symlinks, LaunchAgent links and whether each job is working, tools)
- `bin/launchagent-run <label> <command...>`: stamps `~/.local/state/launchagents/<label>` when the command succeeds, so the doctor can tell a scheduled job has gone stale. Every scheduled LaunchAgent runs through it
- `bin/yt-digest`: video transcript plus on-screen slide text into one `full_context.md` (`uv run --script`)
- `bin/skift-import-taskwarrior`: one-shot `task export` to skift importer (stdlib Python). `--dry-run` (default) prints per-project counts and what could not be mapped, `--plan FILE` writes the JSON requests, `--apply --address URL` sends them and writes a uuid to `project#N` map file. Tests: `python3 scripts/test-skift-import-taskwarrior.py`
- `bin/skift-tw-uuids`: one-shot, gives each imported node a resolved `taskwarrior: <uuid>` comment from the map file so `skift search <uuid>` finds it ([ADR 0072](../doc/adr/0072-skift-replaces-taskwarrior.md)). Idempotent, `--dry-run` reads only
- `bin/skift-tw-dates`: one-shot, carries taskwarrior due/scheduled/wait onto imported nodes as `due:`/`scheduled:` labels and `until` holds. Dry run by default, `--apply` writes
- `bin/skift-due`: read-only list of open nodes with `due:`/`scheduled:` labels, soonest first with overdue marked, plus holds whose `until YYYY-MM-DD` has passed

## Spotlight Management

Spotlight stays enabled (Alfred needs it) with specific directories excluded. See [doc/spotlight-exclusions.md](../doc/spotlight-exclusions.md).

- `bin/spotlight-apply-exclusions`: apply exclusions from `~/.config/spotlight-exclusions`
- `bin/spotlight-expand-patterns`: expand gitignore-style patterns to paths
- `bin/spotlight-add-exclusion`: add a directory via AppleScript UI automation
- `bin/spotlight-list-exclusions`: list current exclusions

## Process Filesystem Activity

- `bin/proc-analyze-activity`: filesystem activity for a background process over a window (presets `spotlight`, `opendirectoryd`, `falcon`, or `-f <pattern>`)
- `bin/proc-monitor-live`: same presets, live view

## Claude Code and Agent Utilities

- `bin/claude-status-line`: status line wrapper around claude-powerline
- `bin/claude-ollama`: launch Claude Code on an Ollama model
- `bin/claude-permissions`: query permissions across all Claude Code config locations
- `bin/claude-deploy-quiet-hook`: PreToolUse hook on `just deploy-*` (wired in `claude/roles/home.jsonc`); returns `ask` when a Brent session was active in the last 5 minutes so auto mode prompts before restarting; `HOMELAB_DEPLOY_EVEN_IF_BUSY=1` in the command skips the check, and an unreachable host comes back as context, never a block (picklehome ADR 0003)
- `bin/claude-memory-home-hook`: PostToolUse hook on Write, Edit and Bash (wired in `claude/roles/home.jsonc`); when a `type: feedback` auto-memory is saved, says where it loads and which wider homes to consider; never blocks. Tests: `scripts/test-memory-home-hook.sh`
- `bin/claude-taskwarrior-freeze-hook`: PreToolUse hook on `task` (wired in `claude/roles/home.jsonc`); denies taskwarrior write subcommands now that skift is the backlog, lets reads and `task sync` through (ADR 0072). Tests: `scripts/test-taskwarrior-freeze-hook.sh`
- `bin/claude-with`: run Claude with a named, isolated `CLAUDE_CONFIG_DIR`
- `bin/claude-headless`: run a nested `claude` in a detached tmux with a clean `env -i`; needs the sandbox off (exit 3 if not). Tests: `scripts/test-claude-headless.sh`; rule: `claude/rules/nested-claude.md`
- `bin/tmux-auto-rename-session`: name tmux sessions after their directory
- `bin/setup-agent-ssh-key`, `bin/check-agent-ssh-key`: create and validate a per-role agent SSH identity ([ADR 0031](../doc/adr/0031-role-scoped-agent-git-identity.md))
- `bin/load-agent-ssh-keys`: load agent keys into launchd's ssh-agent at login so scheduled jobs can sign
- `bin/av-ssh-agent-holds-key`, `bin/retire-agent-ssh-key`, `bin/setup-av-signing-key`: Automic Vault key gate, key retirement, and GPG signing-key setup ([ADR 0059](../doc/adr/0059-automic-vault-for-git-signing-and-agent-ssh.md)). `setup-av-signing-key` needs a terminal, `op` and network, so run it outside the sandbox
- `bin/av-load-from-op`: copy secrets from 1Password into Automic Vault from a map file or `.env.template` (`--dry-run`, `-C DIR`, `KEY...` subset). Saves a key only after 1Password returned the whole value. Needs a terminal for approvals ([ADR 0082](../doc/adr/0082-shared-av-load-from-op-tool.md)); tests: `scripts/test-av-load-from-op.sh`
- `bin/safe <cmd>`: run an agent CLI under agent-safehouse with dotfiles' profiles ([ADR 0060](../doc/adr/0060-agent-safehouse-wrapper.md), [0063](../doc/adr/0063-per-invocation-grants-for-safe.md), [0064](../doc/adr/0064-isolation-policy-for-sandboxed-agents.md))
- `bin/safe-tmux`: drive a `safe` shell from a detached tmux session
- `bin/orb-tidy`: read-only OrbStack/Docker disk report. Classifies images, volumes and stopped containers as re-pullable, rebuildable, regenerable or KEEP (data, in use, unclassified), with the evidence for each verdict. Never deletes. Run outside the sandbox (Docker, registry, `orbctl`). Images are proven by registry digest, `buildx history`, or provenance read from the image. Docker Hub 429s count as keep, rerun later. Tests: `python3 scripts/test-orb-tidy.py` (22 seeded controls, builds and removes `tidyfix*` state)
- `bin/prime-models`: regenerate `prime/models.home.json` from the Ollama Cloud catalog (needs network, run outside the sandbox)
