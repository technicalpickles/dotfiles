---
# dotfiles-cpre
title: Tune auto-mode classifier rules in home.jsonc from denial history
status: in-progress
type: task
created_at: 2026-10-26T16:22:20Z
updated_at: 2026-10-26T16:22:20Z
---

Sorted 171 classifier denials (2026-08-06 to 2026-10-26, via cq) into intended policy vs over-triggering; proposal with ten candidate allow rules is in scratch/automode-denials-2026-10-26.md (gitignored scratch). Taskwarrior: 7f54075f, f54dd775, 198edeb1.

## Checklist

- [x] Pull denials from transcripts and sort them
- [x] Draft rules and write the proposal
- [x] Deploys: option A (classifier prose) plus a PreToolUse quiet hook for the Brent services. Shipped as dotfiles PR 101 (hook + home.jsonc) and picklehome PR 152 (host-side check, exit 75, ADR 0003)
- [x] ./claudeconfig.sh, then claude auto-mode critique (deploy rule reworded from the critique)
- [x] Update picklehome CLAUDE.md deploy note (in picklehome PR 152)
- [x] Annotate the three taskwarrior tasks
- [x] Josh picks the remaining rules: all nine, including R7's edit half (2026-10-26)
- [x] R1-R7, R10 in home.jsonc; task, beans, herdr entries rewritten as prose (taskwarrior.jsonc, beans.jsonc, base.jsonc); README prose note. Branch classifier-allow-rules off deploy-quiet-hook, commit eabd049, regenerated
- [x] Second critique pass: R3 needs a stash or commit-first chain (298d0b2); R2 needs merge evidence and splits `gh pr merge --delete-branch`; R6 adds TLS/Auth Weaken, loopback scope, drops the hook reference
- [x] Open the stacked PR for classifier-allow-rules (base deploy-quiet-hook) once Josh has seen the diff (PR 103)
- [ ] Critique also flagged pre-existing issues to fold into the rules sweep (the `Bash(x:*) in <repo>` syntax is fixed in eabd049). Highest first: the environment's "routine edits to claude/, .claude/rules/, home/" line conflicts with R7's session-scoped condition and blesses home/ shell profiles (Unauthorized Persistence); the `Bash(rm -rf:*) in technicalpickles/dotfiles` soft_deny is permission syntax with a vague rationale (critique offered a rewrite: block rm -rf on pre-existing paths unless the user named them, session-created files fine); the environment text's "routine edits" line reads as clearing Self-Modification; the Sensitive data slot lists ADR/.beans docs as sensitive; the pickled-coi line points at a file the classifier cannot read
