# 75. Role-gated mise tool sets

Date: 2026-12-20

## Status

Accepted

Builds on [ADR 0067](0067-pin-global-mise-tools-and-leave-runtimes-to-projects.md).

## Context

`config/mise/conf.d/` holds the tools every role installs. Some tools belong to fewer roles: `op` only works with the 1Password app on macOS, and terminal tools, the status line and `cship` serve nobody in a cloud session. mise reads everything in `conf.d/`, so a role can't opt out of a file in it.

## Decision

Role-gated tool files live in `config/mise/<set>/` and `miseconfig.sh` links the ones that apply into `conf.d/` (the links are gitignored):

| Set           | Installs on                            |
| ------------- | -------------------------------------- |
| `home/`       | the `home` role                        |
| `macos/`      | macOS                                  |
| `not-remote/` | every role except `claude-code-remote` |

`link_tool_set` also removes a stale link when a machine changes role. Renovate's mise file patterns cover each set directory.

Four things must agree for a set: the tool file, a `link_tool_set` call, a `.gitignore` line per link, and renovate's pattern. `scripts/test-mise-sets.sh` checks them and a basename collision, and runs in CI.

## Consequences

### Positive

- Gating a tool is moving a file between directories.
- A forgotten step fails CI instead of surfacing on a role nobody was running.

### Negative

- A new gating rule means a new set, a `link_tool_set` call and a `.gitignore` line.
- `work`, `work-coder`, `container` and `coi-host` keep `not-remote/` on purpose: `base.jsonc` turns on the `cship` status line and registers `codebase-memory-mcp` on those roles. The role-by-set matrix in `doc/architecture.md` records each cell, and `test-mise-sets.sh` fails when a set has no row. The cost is the `cship` compile on every fresh `container`.
