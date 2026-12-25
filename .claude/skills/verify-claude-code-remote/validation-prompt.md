You are validating a fresh claude-code-remote cloud microVM for a dotfiles repo (checkout in the current directory, tested revision: <branch or main>). Run the checks below and report a table of PASS / FAIL / UNSURE, with one line of evidence per check (the command and what it printed). Don't fix anything, don't commit, and say UNSURE when you can't see the thing directly.

0. Fresh run. Do this before anything else: `claude/skills/verify-cloud-environment/scripts/check-fresh.sh`. If it doesn't print PASS, stop. Report its line and nothing else, because every other check would describe an old install.
1. mise. `mise --version` is 2026.12.x.
2. Role and config. `~/.pickles` points at the checkout; `~/.claude/settings.json` has `sandbox.enabled` false and no `statusLine` key.
3. Clean tree. `git status --short` prints nothing, and `~/.agents/.skill-lock.json` is a regular file (`test -L` fails), not a symlink.
4. Tool set. `config/mise/conf.d/` holds only `dotfiles.toml` and `path.toml` (no `onepassword`, `cship`, `terminal`, `dev-cli`, `codebase-memory`, `skift`).
5. Tools installed. `mise --cd ~ ls --missing` prints nothing. go, node, python, uv and `npm:renovate` are present. fzf, starship, pitchfork, cship, op, ccstatusline, buildkite, bktide, markdownlint-cli2 and codebase-memory-mcp are absent.
6. Skills. `~/.agents/.skill-lock.json` has 42 entries; each is in `~/.agents/skills`; `create-task`, `harbor-exec`, `rewardkit` are present; `create-adapter`, `publish`, `upload-parity-experiments` are not.
7. Claude config. `~/.claude/CLAUDE.md` and `~/.claude/pstack-models.md` are symlinks into the checkout; `~/.claude/rules` links the repo's `claude/rules/` files, except those whose `dotpickles_role` leaves out `claude-code-remote`.
8. Plugins and MCP. `pstack@pstack-claude` and `picklestack`, `wait-for-it`, `git`, `herdr` (all `@pickled-claude-plugins`) are enabled; `PICKLED_GIT_PRIMARY_GUARD` is `off` in the `env` of `~/.claude/settings.json`; no skift marketplace or plugin; `claude mcp list` shows no servers (no qmd, no codebase-memory-mcp, nothing failing).
9. Setup duration. From `/tmp/env-manager.log`, how long the init script ran.
10. Typecheck. `npm run typecheck` exits 0 (it runs `npm ci` first); `jq -r .version node_modules/typescript/package.json` is 5.9.x; `bin/prettier --check claude/mcp-servers.jsonc` exits 0; `git status --short` is still empty afterwards.
11. Agent PATH. Run `.claude/skills/verify-claude-code-remote/scripts/check-agent-path.sh` as its own Bash tool command, exactly as written (no `bash -i`, `mise exec` or `source` in front, which would hide the bug). PASS only if it prints PASS. Then, from `~`, `go version`, `node -v` and `uv --version` match `mise --cd ~ ls --current`.
12. Git identity. `git config user.email` prints an address that isn't `noreply@anthropic.com`, and `test -L ~/.gitconfig` succeeds. "Failed to apply git identity" in `/tmp/env-manager.log` is expected.
