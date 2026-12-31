# 78. Run repo tools from the lockfile, never a global fallback

Date: 2026-12-20

## Status

Accepted

## Context

`npm run typecheck` ran the bare `tsc` script. With no `node_modules`, the shell fell through to the image's global TypeScript 6, which rejected `moduleResolution: node10` with TS5107. CI never saw it because it runs `npm ci` first. Agents hit the same fallthrough with `npx prettier`, which skipped the repo's config and mis-formatted a workflow file.

## Decision

`bin/local-bin <tool>` runs a devDependency from `node_modules/.bin`, running `npm ci --no-audit --no-fund` first when it is missing. `npm run typecheck` and `bin/prettier` go through it. `tsconfig.json` uses `moduleResolution: bundler`, which both TypeScript 5.9 and 6 accept. `scripts/test-local-bin.sh` puts a fake global `tsc` that exits 99 on `PATH` and requires the typecheck to pass anyway. It runs in CI. The rule is in the `CLAUDE.md` rules table.

## Consequences

### Positive

- The same TypeScript runs in CI, locally and in the cloud.
- A new tool is one `bin/` wrapper line.

### Negative

- The first run on a bare checkout spends time on `npm ci`.
- `Bash(npx prettier:*)` in `claude/stacks/node.jsonc` is still allowed and has the same fallthrough. Only `npx tsc` and `tsc` are denied (#193), since the broad `Bash(npx:*)` allow would otherwise cover them.
