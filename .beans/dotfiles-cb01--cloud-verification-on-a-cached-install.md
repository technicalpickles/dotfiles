---
# dotfiles-cb01
title: Make it impossible to verify a cloud environment on a cached install
status: completed
type: task
priority: normal
created_at: 2026-12-25T05:50:18Z
updated_at: 2026-12-25T05:50:18Z
---

Four rounds lost to this: round 3 of the first validation, two on Steading (ADR 0079), and one while fixing dotfiles-m212. The skill left "did install code change?" to the agent.

## Checklist

- [x] Hook that denies a verification launch with no cache-bust since the last one (it keeps its own marker: the transcript is written too late to read)
- [x] `check-fresh.sh` reads the platform's log, because mise installing a tool on first use fooled install times
- [x] Check 0 uses it and stops the run
- [x] Verify in cloud sessions: a busted launch passed all checks, a deliberate launch with no bust got `FAIL: reused build` and exit 1
