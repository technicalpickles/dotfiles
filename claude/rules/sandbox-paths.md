<!-- dotpickles_role: work,container,coi-host -->

## Sandbox Paths: Spell macOS Ones Canonically, Read the Error First

On macOS, an `allowWrite` entry rooted at `/tmp`, `/var`, or `/etc` silently does nothing. Write the `/private` form, and keep the plain spelling beside it if the config is shared with Linux.

**Why:** those three are symlinks into `/private`, and Seatbelt matches the resolved path. The entry looks correct in `settings.json` the whole time.

**How to apply:**

- In dotfiles, `claudeconfig.sh` adds the `/private` twins and the per-user `/var/folders` dirs, so `claude/roles/*.jsonc` keeps the natural spelling ([ADR 0050](~/github.com/technicalpickles/dotfiles/doc/adr/0050-canonicalize-sandbox-allowwrite-paths.md)). Any other repo spells them out: `/private$(getconf DARWIN_USER_TEMP_DIR)`, never a hardcoded hash.
- `operation not permitted` can be the sandbox. `no such file or directory` is a missing dir: `mkdir -p` first.
- Test a candidate live in `.claude/settings.local.json`, then revert. Settings edits need no restart.
- Claude Code's own config files (`~/.claude/settings.json` included) stay denied whatever `allowWrite` says. Use `dangerouslyDisableSandbox` for those.
