---
# dotfiles-lslf
title: Shellcheck every shell script
status: completed
type: task
priority: normal
created_at: 2026-12-20T04:30:00Z
updated_at: 2026-12-20T04:30:00Z
---

Scripts carried `# shellcheck` directives, but nothing ran shellcheck. Add it to the repo's mise.toml, gate it in scripts/test, and fix what it finds.

## Checklist

- [x] shellcheck 0.12.0 in mise.toml; CI installs mise.toml tools with jdx/mise-action instead of setup-node
- [x] scripts/test-shellcheck.sh over every tracked bash/sh script at warning severity; .shellcheckrc for SC1090/SC1091/SC2155
- [x] Fix real bugs: trace-command IPv6 sockets reported as IPv4; grep -q pipefail races; permissions-manager parse_entries read $1 instead of stdin; analyze-wildcards matched ":*" but entries end ":*)"; spotlight-expand-patterns --validate did nothing
- [x] Inline disables with a reason for the false positives
- [x] lefthook pre-commit shellcheck on .sh/.bash
- [x] fd from config/mise/conf.d instead of the Brewfile, so Linux roles get it for the tmux palette
