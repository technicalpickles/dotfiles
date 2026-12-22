# LaunchAgents

Custom LaunchAgents for macOS startup tasks.

## What are LaunchAgents?

LaunchAgents are macOS's native way to run programs automatically at login or on a schedule. They're managed by `launchd`, the system service manager.

**LaunchAgents vs LaunchDaemons:**

- **LaunchAgents** (`~/Library/LaunchAgents/`): Run in user context, start at login
- **LaunchDaemons** (`/Library/LaunchDaemons/`): Run as root, start at system boot

## Available Agents

### `com.pickles.ccusage-refresh.plist`

Keeps the ccusage cache warm for the tmux status bar's Claude spend (`bin/claude-spend-today`).

**What it does:**

- Runs `bin/ccusage-refresh` (via `~/.pickles/bin`, in a login shell) every 5 minutes, plus once at login
- Logs to `/tmp/com.pickles.ccusage-refresh.{out,err}`; `ccusage-refresh --status` shows the cache's age and size

### `com.technicalpickles.karabiner-wake-fix.plist`

Forces Karabiner's Core-Service daemon to restart immediately on wake instead of waiting
through its own ~10s internal reconnect delay (observed as a dead gap in
`/var/log/karabiner/core_service.log` between event tap teardown and device_grabber
restart -- see [ADR 0045](../doc/adr/0045-sudoers.d-templates-for-launchagent-root-actions.md)
and [upstream issue #3808](https://github.com/pqrs-org/Karabiner-Elements/issues/3808)).

**Role:** home only (Karabiner is a home-role tool; installed by `karabinerconfig.sh`, not managed by hand).

**What it does:**

- Runs `sleepwatcher -w bin/karabiner-wake-fix.sh` (`KeepAlive` + `RunAtLoad`, stays resident watching for wake)
- On wake, the script runs `sudo launchctl kickstart -k system/org.pqrs.service.daemon.Karabiner-Core-Service`
- Logs to `/tmp/com.technicalpickles.karabiner-wake-fix.{out,err}`

**Requires sudo:** uses the scoped `NOPASSWD` sudoers rule installed by `karabinerconfig.sh` at `/etc/sudoers.d/karabiner-wake-fix` (see ADR 0045) -- passwordless for that exact `launchctl kickstart` command only.

### `com.technicalpickles.agent-ssh-keys.plist`

Loads the role-scoped agent SSH keys ([ADR 0031](../doc/adr/0031-role-scoped-agent-git-identity.md)) into launchd's ssh-agent at login, so unattended jobs can sign commits.

**What it does:**

- Runs `bin/load-agent-ssh-keys`, which `ssh-add --apple-use-keychain`s every `~/.ssh/agents/*/id_ed25519` that isn't already in the agent, skipping keys Automic Vault's agent serves ([ADR 0059](../doc/adr/0059-automic-vault-for-git-signing-and-agent-ssh.md)). On AV machines it's effectively a no-op, and launchd jobs that sign or push go through AV, which may fail closed without a Verified Launcher.
- At login it can run before AV's socket is up, so on a machine where ssh uses AV's agent, a key with no private file is retried for up to 60s
- `RunAtLoad` only -- launchd's agent is per-login-session, so one load at session start covers every scheduled job for that session
- Logs to `/tmp/com.technicalpickles.agent-ssh-keys.{out,err}`

**Why it's needed:** there are two ssh-agents on a Mac, and only one of them was ever populated.

|           | socket                                   | populated by                           | reachable from                                |
| --------- | ---------------------------------------- | -------------------------------------- | --------------------------------------------- |
| launchd's | `/var/run/com.apple.launchd.*/Listeners` | **this agent** (previously nothing)    | every launchd job, every GUI-launched process |
| fish's    | `~/.ssh/agent/s.*`                       | `config/fish/conf.d/ssh-keychain.fish` | interactive fish shells and their descendants |

Anything descended from a terminal got the fish agent, populated, so commit signing worked. Anything scheduled got launchd's, empty, so signing prompted on a tty that wasn't there. This agent is the missing half of that pattern: it is to launchd's agent what `ssh-keychain.fish` is to fish's.

**Prerequisite:** the key passphrase has to be in the login keychain. `bin/setup-agent-ssh-key` does this; to do it by hand, run `ssh-add --apple-use-keychain ~/.ssh/agents/<role>/id_ed25519` once from a terminal. `bin/check-agent-ssh-key <role>` verifies the whole chain.

### `arm64-macos/com.technicalpickles.qmd-refresh.plist`

Refreshes QMD semantic search index for the Obsidian vault.

**Platform:** arm64 macOS only (gated by `running_arm64_macos`; see "Platform-gated agents" below).

**What it does:**

- Runs `qmd update && qmd embed` (via the `bin/qmd` wrapper) to refresh text and vector indexes
- Runs every 15 minutes (at :00, :15, :30, :45)
- Logs to `/tmp/com.technicalpickles.qmd-refresh.{out,err}`

**Prerequisites:**

- QMD runs through `bin/qmd` (on PATH via `~/.pickles/bin`), which execs `@tobilu/qmd` under a pinned Node version with `mise exec`. Override the version with `QMD_NODE_VERSION` (default `24`).
- Collection configured: `qmd collection add ~/Vaults/pickled-knowledge --name second-brain`

### `arm64-macos/com.technicalpickles.qmd-mcp.plist`

Runs QMD as an HTTP MCP server so Claude (and other agents) can search the vault.

**Platform:** arm64 macOS only (gated by `running_arm64_macos`; see "Platform-gated agents" below).

**What it does:**

- Runs `qmd mcp --http --port 18181` (via the `bin/qmd` wrapper), bound to `localhost` only
- `KeepAlive` + `RunAtLoad`: stays up and restarts if it dies (long-lived query server)
- Sets `QMD_METAL_KEEP_RESIDENCY=1` (qmd doctor recommends this for long-lived Metal processes)
- Health check: `curl http://localhost:18181/health`; MCP endpoint is `POST /mcp`
- Logs to `/tmp/com.technicalpickles.qmd-mcp.{out,err}`

**Claude registration** (not managed here -- lives in `~/.claude.json` via the CLI):

```bash
claude mcp add --transport http qmd http://localhost:18181/mcp --scope user
```

### `com.technicalpickles.cbm-reindex.plist`

Keeps the codebase-memory-mcp graph current for every pickletown repo, not just the ones with an open MCP session (CBM's own watcher only follows repos a session is attached to).

**What it does:**

- Runs `bin/cbm-reindex` hourly (`StartInterval` 3600, not at load), as a `Background` process with low-priority I/O
- Indexes each repo's default checkout under `~/pickleton/repos` (`worktrees/main` or `checkout`), or under `~/github.com/technicalpickles` (plain checkouts) on machines without pickletown (`CBM_REPOS` overrides), under CBM's default path-derived project name, the same one a session there queries and watches, skipping branch worktrees
- Logs only when node/edge counts changed or something failed, to `/tmp/com.technicalpickles.cbm-reindex.{out,err}`

**Prerequisites:** `codebase-memory-mcp` installed by mise (`config/mise/not-remote/codebase-memory.toml`), and `gtimeout` from Homebrew `coreutils` (in `Brewfile`). Each repo's index call is capped at 30 minutes (`CBM_REINDEX_TIMEOUT`), so one hung call can't hold the lock forever. A repo that keeps timing out shows up as `index failed: <repo>` / `timed out` in the log; add it to `EXCLUDE` in the script.

### `home/com.technicalpickles.task-sync.plist`

Syncs Taskwarrior (TaskChampion) history to the personal sync server so tasks stay in sync across machines.

**Role:** home only (gated by `running_home_role`; see "Role-gated agents" below) -- sync creds come from the personal `picklehome` 1Password vault (see `taskrc.sh`), so this has no meaning on the work role.

**What it does:**

- Runs `task sync` via a login shell (so `task` resolves from PATH the same as an interactive shell)
- Runs every 30 minutes (at :00 and :30), plus once at login
- Logs to `/tmp/com.technicalpickles.task-sync.{out,err}`

**Prerequisites:**

- `~/.config/task/sync.rc` populated with real sync creds (written by `taskrc.sh` from `op://picklehome/TaskChampion Sync`)

### `home/com.technicalpickles.slacrawl-sync.plist`

Archives Slack Desktop's cached messages into `~/.slacrawl/slacrawl.db` with [slacrawl](https://github.com/openclaw/slacrawl), so older messages stay searchable after Slack drops them from its cache.

**Role:** home only (gated by `running_home_role`; see "Role-gated agents" below).

**What it does:**

- Runs `bin/slacrawl-sync` at 12:00 and 21:00. It reads local files only, with no Slack token
- Skips the sync when Slack's saved messages haven't changed, because each sync grows the database by about 0.5MB even with nothing new. `slacrawl-sync --force` syncs anyway
- Logs counts, never message text, to `/tmp/com.technicalpickles.slacrawl-sync.{out,err}`
- Exits 3 with a warning when the counts from `slacrawl --json doctor` look wrong (blobs not decoded, no messages, fewer than before), and syncs again next run

**Prerequisites:**

- `slacrawl` installed by mise (`config/mise/home/slacrawl.toml`), and `node`, which it needs to decode messages
- `~/.slacrawl/config.toml`, created by `slacrawl init` and not managed here. Set `include_drafts = false` under `[slack.desktop]` before the first sync, or unsent drafts get archived too

## Setup

The `install.sh` script automatically symlinks all `.plist` files from this directory to `~/Library/LaunchAgents/`. Plists in platform-gated subdirectories (e.g. `arm64-macos/`) are linked only when the host matches.

## Platform-gated agents

Agents that only make sense on a specific platform live in a subdirectory whose name matches a predicate in `functions.sh`:

| Subdirectory   | Predicate             | Linked when                    |
| -------------- | --------------------- | ------------------------------ |
| `arm64-macos/` | `running_arm64_macos` | host is macOS on Apple Silicon |

To add a new gate, add a predicate to `functions.sh` and a matching loop in `symlinks.sh`. Drop plists in the corresponding subdirectory; nothing else changes.

Moving a plist between gates (e.g. top-level -> `arm64-macos/`) leaves behind a dangling `~/Library/LaunchAgents` symlink pointing at the old path. `symlinks.sh` detects these and repoints them to the plist's new location, then force-reloads via `launchctl unload`/`load`. This reload is necessary because a reboot alone isn't enough: launchd caches the already-loaded job in memory and won't notice the plist moved until its next full re-scan, which can itself silently fail if the symlink is still dangling at that point.

## Role-gated agents

Agents that only make sense for one `DOTPICKLES_ROLE` (see [doc/architecture.md](../doc/architecture.md)) live in a subdirectory whose name matches a role predicate in `functions.sh`:

| Subdirectory | Predicate           | Linked when                                |
| ------------ | ------------------- | ------------------------------------------ |
| `home/`      | `running_home_role` | `DOTPICKLES_ROLE` is `home` (and on macOS) |

Same extension mechanism as platform-gated agents above: add a predicate, add a matching loop in `symlinks.sh`, drop plists in the subdirectory.

Manual installation:

```bash
# Link the agents
./symlinks.sh

# Load an agent now, without a reboot
./launchagents.sh load com.technicalpickles.agent-ssh-keys

# Check status
./launchagents.sh status com.technicalpickles.agent-ssh-keys

# Unload if needed
./launchagents.sh unload com.technicalpickles.agent-ssh-keys
```

## Testing

`launchagents.sh` takes a label (with or without `.plist`) for `load`, `unload`, `reload`, `status`, `logs` and `validate`, and `list` shows every agent. The examples use `com.technicalpickles.agent-ssh-keys`, which runs once at load and logs to `/tmp`, so each step shows a result.

1. **Run the command by hand** with the plist's exact arguments, since launchd won't give it your shell's PATH or aliases:

   ```bash
   ~/.pickles/bin/load-agent-ssh-keys
   ```

2. **Validate the plist:**

   ```bash
   ./launchagents.sh validate com.technicalpickles.agent-ssh-keys
   ```

3. **Load it without a reboot.** An agent with `RunAtLoad` runs now; one on `StartInterval` or `StartCalendarInterval` alone waits for its first slot, so `launchctl kickstart gui/$(id -u)/<label>` runs it immediately:

   ```bash
   ./launchagents.sh load com.technicalpickles.agent-ssh-keys
   ```

4. **Check that it ran.** `logs` prints the `/tmp/<label>.{out,err}` files and the last 5 minutes of system log:

   ```bash
   ./launchagents.sh status com.technicalpickles.agent-ssh-keys
   ./launchagents.sh logs com.technicalpickles.agent-ssh-keys
   ```

5. **After editing the plist, reload it.** launchd keeps the loaded copy in memory until then:

   ```bash
   ./launchagents.sh reload com.technicalpickles.agent-ssh-keys
   ```

6. **Reboot once** and check `status` and `logs` again, for agents that matter at login.

## Troubleshooting

### Agent isn't loading

```bash
# Is it linked, and does the link resolve?
ls -la ~/Library/LaunchAgents/ < label > .plist

# Check for errors in the plist file
plutil -lint ~/Library/LaunchAgents/ < label > .plist

# Is launchd tracking it?
launchctl list | grep technicalpickles

# Check launchd logs
log show --predicate 'subsystem == "com.apple.launchd"' --last 30m
```

### Sudo password required

LaunchAgents run without a terminal, so interactive sudo won't work. Grant the one command the agent needs with a `NOPASSWD` rule in `/etc/sudoers.d/`, installed from a template by the script that owns the agent, the way `karabinerconfig.sh` does for `karabiner-wake-fix` ([ADR 0045](../doc/adr/0045-sudoers.d-templates-for-launchagent-root-actions.md)). Never a blanket rule.

### Command runs but doesn't work

Check:

- Full paths are used (no relative paths or aliases)
- Environment variables are set explicitly (PATH isn't inherited)
- `./launchagents.sh logs <label>` for errors

### Want to disable an agent

```bash
./launchagents.sh unload <label>
# Or delete the symlink:
rm ~/Library/LaunchAgents/<label>.plist
```

## Checking health

`bin/dotfiles-doctor` fails when an agent isn't loaded, its last run exited non-zero or died to a signal, or a `KeepAlive` agent isn't running. For a scheduled agent it also fails when the last success is older than twice the largest gap between runs.

launchd keeps no record of the last success, so scheduled agents run through `bin/launchagent-run <label> <command...>`, which touches `~/.local/state/launchagents/<label>` when the command exits 0. An agent with no stamp is measured from when its plist was linked. Staleness isn't judged just after waking from sleep, for as long as the gap between runs, up to an hour.

After a plist changes, reload the agent (`./launchagents.sh reload <label>`): launchd runs the copy it already has in memory, so the doctor reports `no recorded success (reload it?)` until you do.

## Creating New Agents

1. **Create a plist file** in this directory following the naming convention:

   ```
   com.technicalpickles.{descriptive-name}.plist
   ```

2. **Use absolute paths** for all commands and files

3. **Set logging paths** for debugging:

   ```xml
   <key>StandardOutPath</key>
   <string>/tmp/com.technicalpickles.{name}.out</string>
   <key>StandardErrorPath</key>
   <string>/tmp/com.technicalpickles.{name}.err</string>
   ```

4. **Run a scheduled agent through the wrapper**, with its own `Label` (`scripts/test-launchagent-run.sh` fails otherwise):

   ```xml
   <key>ProgramArguments</key>
   <array>
       <string>/bin/bash</string>
       <string>-c</string>
       <string>exec $HOME/.pickles/bin/launchagent-run com.technicalpickles.{name} $HOME/.pickles/bin/{name}</string>
   </array>
   ```

   The doctor reads `StartInterval` and `StartCalendarInterval` with `Minute`, `Hour` and `Weekday`. It fails on `Day`, `Month` or a `KeepAlive` dictionary until it learns them.

5. **Test thoroughly** before committing:

   - Validate plist syntax: `plutil -lint your-file.plist`
   - Load and test: `./launchagents.sh load {name}`
   - Check logs after loading
   - Test after a full reboot

6. **Document it** in this README

## Key Properties Reference

| Property                | Description           | Common Values               |
| ----------------------- | --------------------- | --------------------------- |
| `Label`                 | Unique identifier     | `com.technicalpickles.name` |
| `ProgramArguments`      | Command to run        | Array of command + args     |
| `RunAtLoad`             | Run at startup        | `true`/`false`              |
| `KeepAlive`             | Keep running          | `true`/`false`              |
| `StartInterval`         | Run every N seconds   | Integer (seconds)           |
| `StartCalendarInterval` | Run at specific times | Dict with time fields       |
| `StandardOutPath`       | Stdout log location   | Path string                 |
| `StandardErrorPath`     | Stderr log location   | Path string                 |
| `WorkingDirectory`      | Working directory     | Path string                 |
| `EnvironmentVariables`  | Set environment vars  | Dict of key/value pairs     |

## Resources

- [launchd.info](https://www.launchd.info/) - Comprehensive guide
- [Apple Developer: Creating Launch Daemons and Agents](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html)
- [launchctl man page](https://ss64.com/osx/launchctl.html)
