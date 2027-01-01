# Typecheck

`npm run typecheck` works on a fresh microVM with no `node_modules`.

## Sub-features

- `typecheck-local` it installs and runs the repo's TypeScript (5.9.x), never the image's global one.
- `typecheck-prettier` `bin/prettier --check` passes.

## How to get to it (user POV)

- Run `npm run typecheck` in a fresh cloud session.

## Driving it with the claude-code-remote tools

Preconditions: fresh child session; network allows the npm registry.

- **Typecheck.** Check 10: `npm run typecheck` exits 0 after an `npm ci`; `jq -r .version node_modules/typescript/package.json` is 5.9.x (permission rules deny commands that name `tsc`).
- **Prettier.** `bin/prettier --check claude/mcp-servers.jsonc` exits 0. Tree stays clean.

## Gotchas

- The image's global `/opt/node22/bin/tsc` is TypeScript 6, which raised TS5107 with the old `moduleResolution`. A bare `tsc` falls through to it. `bin/local-bin` and `scripts/test-local-bin.sh` are the guard.
- Don't judge with `npx tsc` or `npx prettier`; they skip the repo's pinned versions and config.
