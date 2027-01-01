# Architecture

## Role-Based Configuration System

The central architectural pattern is **role-based adaptation**. The role is determined once during installation and affects:

- **Git identity & signing**: Different email/name and SSH key selection
- **Brewfile selection**: `Brewfile` + `Brewfile.$ROLE` are merged during brew bundle
- **Shell environment**: Various configs conditionally load based on role

The canonical role values are `home`, `work`, `work-coder`, `container`, and `claude-code-remote` (see [ADR 0035](adr/0035-canonical-dotpickles-role-names.md), [ADR 0040](adr/0040-claude-code-remote-role.md), and [ADR 0058](adr/0058-work-coder-role.md), amended by ADR 0081). Detection precedence: `claude-code-remote` when `CLAUDE_CODE_REMOTE=true` (Claude Code on the web; cloud is also a container, so this must win), then `work-coder` when `CODER=true` (a Coder workspace; its devcontainers are also containers), then `container` inside containers, then the role named in `~/.config/dotpickles-role` (one line; a missing, empty or unknown value is ignored; `install.sh --role home|work` writes it), then `work` when the machine's name matches `josh-nichols-*`, otherwise `home`. The name is `scutil --get LocalHostName` where `scutil` exists (macOS; it is found at `/usr/sbin/scutil` even when `/usr/sbin` isn't on `PATH`, as in LaunchAgents), never `hostname`, which falls back to reverse DNS there and once picked up a stale router record ([ADR 0081](adr/0081-pick-the-role-from-a-file-then-the-local-hostname.md)); on Linux it is `hostname`. The same check is duplicated across bash, fish, and zsh because they can't share one snippet: bash scripts get it from `dotpickles_detect_role` in [functions.sh](../functions.sh) (sourced by [install.sh](../install.sh) and standalone setup scripts), while the interactive shells set it themselves in [config/fish/conf.d/dotpickles-role.fish](../config/fish/conf.d/dotpickles-role.fish) [home/.zshenv](../home/.zshenv) and [home/.bashrc](../home/.bashrc). `scripts/test-dotpickles-role.sh` checks that they agree. The canonical-name list and a fail-loud guard ([ADR 0036](adr/0036-fail-loud-role-resolution.md)) keep the copies from drifting silently. The fish copy lives in `conf.d/` (not `config.fish`) on purpose: fish sources `conf.d/*.fish` before `config.fish`, and the starship prompt reads `DOTPICKLES_ROLE` at init time, so the role must be set first.

In a Claude Code cloud session (a Firecracker microVM, so already isolated), the environment's setup script runs `./install.sh --yes --role claude-code-remote`. The role makes that run lean: install.sh bootstraps mise from the GitHub release, installs only the tool sets that apply (`config/mise/not-remote/` and `macos/` are skipped, see [miseconfig.sh](../miseconfig.sh)), skips the terminal-UI scripts (tmux, fish, bash, herdr, prime), copies the skill lock instead of linking it so the tracked file stays clean, and `claudeconfig.sh` turns the sandbox and statusline off and skips MCP servers and plugins whose `excludeRoles` name the role (qmd, codebase-memory-mcp, the skift plugin). There is no agent SSH identity (git goes through the GitHub integration). The `verify-claude-code-remote` skill checks all of this on a fresh session. Per-repo plugins are a separate mechanism: [cloud-project-setup.sh](../cloud-project-setup.sh) stamps a committed `.claude/settings.json` (`extraKnownMarketplaces` + `enabledPlugins`) from the shared [claude/marketplaces.jsonc](../claude/marketplaces.jsonc) manifest, since cloud only reads a repo's committed settings (see [ADR 0041](adr/0041-project-level-claude-plugin-bootstrap.md)). Its local counterpart, [local-project-setup.sh](../local-project-setup.sh), does the opposite: it stamps a repo's gitignored `.claude/settings.local.json` with `permissions.additionalDirectories` from the [claude/cross-repo-access.jsonc](../claude/cross-repo-access.jsonc) manifest, so a session rooted in one personal repo can read/write a sibling repo it routinely reaches into (e.g. `pickleclaw` deploying into `picklehome`) without the sandbox blocking it (see ADR 0057).

### mise tool sets by role

`config/mise/conf.d/` installs on every role. Each other directory under `config/mise/` is a role-gated set that [miseconfig.sh](../miseconfig.sh) links into `conf.d/` where it applies. The table is the decision for each role; `scripts/test-mise-sets.sh` fails when a set directory has no row here or a row names a set that doesn't exist.

| Set           | home                                                  | work                                             | work-coder                                                                    | container                                                                                               | claude-code-remote                                                                             | coi-host                                                                |
| ------------- | ----------------------------------------------------- | ------------------------------------------------ | ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| `home/`       | Yes: the personal machine that uses skift and Cursor  | No: personal tools on an employer laptop         | No: employer workspace, and skift's server is personal                        | No: a project's environment; the skift backlog and Cursor CLI are personal-machine tools                | No: skift manages itself in its own repo (ADR 0076), and nobody drives Cursor from the cloud   | No: the VM hosts agent containers, and neither tool is used on the host |
| `macos/`      | Yes: a Mac with the 1Password app                     | Yes: a Mac with the 1Password app                | No: Linux VM with no 1Password app for `op` to talk to                        | No: Linux, no 1Password app                                                                             | No: Linux, and `cache.agilebits.com` isn't reachable                                           | No: Linux VM                                                            |
| `not-remote/` | Yes: a person at a terminal, cship status line, hooks | Yes: same as home, and bk/bktide serve work's CI | Yes: a person works in its terminal; `dev-cli.toml` is there so Coder gets bk | Yes: Claude runs with base's cship status line and registers codebase-memory-mcp, so both need binaries | No: no terminal, status line off, codebase-memory-mcp excluded, cship costs ~100s per fresh VM | Yes: a person SSHes in and runs Claude with base's cship status line    |

`macos/` follows the OS, not the role (`running_macos`); its cells say what each role's OS gets. Every role except `claude-code-remote` keeps `base.jsonc`'s `statusLine: cship` and the `codebase-memory-mcp` server (`claude/mcp-servers.jsonc`), so dropping `not-remote/` anywhere else breaks the status line and fails that MCP server on every session start.

## Symlink-Based File Management

Configuration files live in the repo under `home/` and `config/`, then [symlinks.sh](../symlinks.sh) creates symlinks:

- `home/*` → `$HOME/*` (dotfiles like `.bashrc`, `.tmux.conf`)
- `config/*` → `$HOME/.config/*` (modern XDG config directories)
- `LaunchAgents/*.plist` → `$HOME/Library/LaunchAgents/*` (macOS only)

On `claude-code-remote` only the few files a cloud session uses are linked ([ADR 0080](adr/0080-link-only-what-a-cloud-session-uses.md)).

The `link_directory_contents()` function in [functions.sh:58-76](../functions.sh#L58-L76) handles the symlinking with safety checks.

## Dynamic Git Configuration

Git settings are **generated**, not static. [gitconfig.sh](../gitconfig.sh) rebuilds `~/.gitconfig.local` by:

1. Deleting the old version
2. Enabling git maintenance for all repos in `~/workspace/`
3. Conditionally including config fragments from `home/.gitconfig.d/` based on:
   - Available commands (delta, gh, git-duet, fzf, code/code-insiders)
   - Operating system (macOS)
   - Role (home/work)
   - 1Password availability (for SSH signing on home)

`~/.gitconfig.local` should never be edited manually or committed. The base config at [home/.gitconfig](../home/.gitconfig) includes this generated file.

## SSH Configuration

SSH settings are managed through `ssh/config.d/` fragments using SSH's native `Include` directive. See [ADR 0024](adr/0024-versioned-ssh-config-with-config-d.md) for the full rationale.

`sshconfig.sh` symlinks the versioned fragments, generates local-only ones, and ensures `~/.ssh/config` starts with `Include ~/.ssh/config.d/*`. Called by `install.sh`.

See [ssh/CLAUDE.md](../ssh/CLAUDE.md) for working with SSH config.

## Shell Environment Structure

**Fish** is the primary shell. Configuration is modular:

- [config/fish/config.fish](../config/fish/config.fish) is the main entry point
- [config/fish/conf.d/](../config/fish/conf.d/) contains autoloaded configs

**Starship** provides the shell prompt across all shells (fish, bash, zsh) for consistency. See [ADR 0007](adr/0007-switch-to-starship.md).

**Bash** configs in [home/.bash_profile](../home/.bash_profile) and [home/.bashrc](../home/.bashrc) provide fallback support.

See [config/fish/CLAUDE.md](../config/fish/CLAUDE.md) for working with shell config.

## Environment Detection with envsense

The repo uses [envsense](https://github.com/technicalpickles/envsense) for detecting runtime environments (IDEs, agents, CI, terminals). This allows adaptive behavior like setting the correct `EDITOR` when running inside Cursor vs Claude Code vs a terminal.

See [ADR 0009](adr/0009-use-envsense-for-environment-detection.md).

## Brewfile Management

Homebrew packages are managed through **merged Brewfiles**:

- [Brewfile](../Brewfile): Common packages (fish, git, nvim, fzf, jq, etc.)
- `Brewfile.$ROLE`: Role-specific additions (home or work)

The `brew_bundle()` function in [functions.sh:99-103](../functions.sh#L99-L103) concatenates these files and pipes to `brew bundle`.

## LaunchAgents for macOS Automation

The [LaunchAgents/](../LaunchAgents/) directory contains `.plist` files for macOS launch agents. These are symlinked and can be managed with [launchagents.sh](../launchagents.sh).

## Synthetic Workspace Symlink (Work Only)

On **work** machines running **macOS**, the installation automatically creates a `/workspace` symlink pointing to `~/workspace` via macOS's synthetic filesystem feature (`/etc/synthetic.conf`).

The `setup_synthetic_workspace()` function in [functions.sh:172-211](../functions.sh#L172-L211) manages this. Called only when `DOTPICKLES_ROLE=work`.

## Key Utilities

[functions.sh](../functions.sh) provides reusable helpers:

- `running_macos()` / `running_codespaces()`: Platform detection
- `command_available()`: Check if command exists
- `brew_available()` / `fzf_available()` / `fish_available()`: Tool checks
- `load_brew_shellenv()`: Load Homebrew environment in scripts
- `vscode_command()`: Detect code vs code-insiders
- `link_directory_contents()` / `link()`: Safe symlink creation with overwrite prompts

## Tool Choices

- **mise**: Version manager for ruby, node, python, etc. (see [ADR 0006](adr/0006-switch-to-mise.md))
- **starship**: Cross-shell prompt (see [ADR 0007](adr/0007-switch-to-starship.md))
- **envsense**: Environment detection (see [ADR 0009](adr/0009-use-envsense-for-environment-detection.md))
- **prettier**: Code formatting (see [ADR 0005](adr/0005-editorconfig-and-prettier.md))
- **fzf.fish**: Enhanced fzf integration (see [ADR 0004](adr/0004-switch-to-fzf-fish.md))
