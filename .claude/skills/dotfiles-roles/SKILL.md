---
name: dotfiles-roles
description: Add, move or gate something by DOTPICKLES_ROLE in this dotfiles repo (a mise tool, an MCP server, a plugin marketplace, a Claude setting, an install step), or try a role locally. Use before editing config/mise/**, claude/roles/**, claude/mcp-servers.jsonc, claude/marketplaces.jsonc or install.sh for a specific role, and when a change should behave differently on claude-code-remote, work or home.
---

# Iterating on dotfiles roles

The role comes from `dotpickles_detect_role` in `functions.sh` (order and canonical names: [doc/architecture.md](../../../doc/architecture.md)). A role-gated change touches several files that nothing else keeps in step, so pick the case below and follow its list.

## A mise tool

Pick the set by who needs it:

| Set                       | Installs on                            |
| ------------------------- | -------------------------------------- |
| `config/mise/conf.d/`     | every role (versioned, no link)        |
| `config/mise/not-remote/` | every role except `claude-code-remote` |
| `config/mise/home/`       | `home` only                            |
| `config/mise/macos/`      | macOS only                             |

Which roles each set applies to, and why, is the matrix in [doc/architecture.md](../../../doc/architecture.md#mise-tool-sets-by-role). A new set needs a row there. A new file in a set needs a `.gitignore` line for `config/mise/conf.d/<name>.toml`. A new set needs a `link_tool_set` call in `miseconfig.sh` and its name in renovate's `managerFilePatterns`. `scripts/test-mise-sets.sh` fails on a miss, so run it.

A tool that compiles from source (cargo, `go install`) is slow on a cloud role. Keep it in `not-remote/` unless the cloud needs it.

## An MCP server, marketplace or plugin

Every entry needs an explicit `excludeRoles` (`[]` runs everywhere); `scripts/test-exclude-roles.sh` fails on an omission or an unknown role. Set `excludeRoles: ["claude-code-remote"]` (and any other role) in `claude/mcp-servers.jsonc` or `claude/marketplaces.jsonc`. Plugins from an excluded marketplace are skipped by `configure-marketplaces.sh`. A server that can't connect on a role shows up as a failure in the cloud session's `/mcp`.

## A Claude setting

Per-role overrides live in `claude/roles/<role>.jsonc`, merged over `base.jsonc` by `claudeconfig.sh`. A `null` top-level key deletes the setting after the merge. Edit sources under `claude/`, never `~/.claude/`.

## An install step

`install.sh` gates on `$DOTPICKLES_ROLE`. The terminal-UI, SSH and taskwarrior scripts are skipped on `claude-code-remote`, and only the files in `cloud_links` (`functions.sh`) are linked there ([ADR 0080](../../../doc/adr/0080-link-only-what-a-cloud-session-uses.md)). `skills.sh` copies the lock there and links it elsewhere.

## Try it

- Locally: run `./install.sh --yes --role <role>` from a script or mise task, never with an inline `ROLE=... cmd`. `--role` also takes `--role=<role>`.
- On the real target: use the `verify-claude-code-remote` skill. A local run can't show a fresh microVM, a blocked host or a cached setup.
- Before pushing: `npm test`.
