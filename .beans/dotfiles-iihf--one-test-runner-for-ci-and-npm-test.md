---
# dotfiles-iihf
title: One test runner for CI and npm test
status: completed
type: task
priority: normal
created_at: 2026-12-20T04:00:00Z
updated_at: 2026-12-20T04:00:00Z
---

CI ran 9 hand-wired jobs, one per test script, and `npm test` ran only lint. Five tests ran nowhere: test-link.sh, test-repoint-dangling-launchagents.sh, test-skift-import-taskwarrior.py, bin/test-read-json, and the manual-only test-orb-tidy.py. Two of those always exited 0.

## Checklist

- [x] scripts/test runs every scripts/test-*, skipping ones marked `# test: manual`
- [x] Move bin/test-read-json to scripts/test-read-json.sh
- [x] test-link.sh and test-repoint-dangling-launchagents.sh exit non-zero on failure
- [x] npm test runs lint then scripts/test
- [x] ci.yml: one job
- [x] lefthook: drop the example boilerplate, pre-push runs scripts/test
- [x] link(): `ln -Ff -s` -> `ln -sfn` (Ubuntu runner's uutils ln rejects -F), plus a test for repointing a symlink to a directory
- [x] Docs: CLAUDE.md, dotfiles-roles skill, marketplaces.jsonc comment
