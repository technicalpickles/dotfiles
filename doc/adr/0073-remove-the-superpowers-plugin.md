# 73. Remove the superpowers plugin

Date: 2026-12-11

## Status

Accepted

## Context

superpowers' skills (brainstorming, writing-plans, subagent-driven-development, finishing-a-development-branch) were the default workflow for a year. A session-history query on 2026-12-11 showed it had mostly stopped firing: zero sessions in November and three calls in December, against 21 for pstack's poteto-mode. The doc location and shape it enforced (`docs/superpowers/specs|plans`) now come from the `write-a-doc` home playbook instead.

Keeping it also kept a session-start mandate that said superpowers "still applies" next to pstack's, and a 6.4.2 pin that held the whole marketplace's autoUpdate off.

## Decision

- **Drop `superpowers@superpowers-marketplace`** from the `core` and `dev` profiles, the `Skill(superpowers:*)` allow rules in `claude/stacks/skills.jsonc`, and the fitout `superpowers` profile.
- **Drop `superpowers-lab` and `superpowers-developing-for-claude-code` too.** Neither is used.
- **Keep the marketplace.** It still ships `elements-of-style` (writing-voice calls it) and `superpowers-chrome`. The pin is gone, so autoUpdate goes back on, per the release steps the pin comment used to carry.
- **Uninstalling stays manual**, as in [ADR 68](0068-role-scoped-plugin-disables-and-craftdesk-removal.md): `claude plugin uninstall superpowers@superpowers-marketplace` at each scope.
- **Remove the `craftdesk.json` and `craftdesk.lock` leftovers.** ADR 68 removed craftdesk but missed the two files at the repo root, and `craftdesk.json` still listed superpowers.
- **Move `doc/superpowers/` into `doc/plans/`.**

## Consequences

- Skills in `pickled-claude-plugins` that invoked `superpowers:*` need replacements, done in a separate PR there.
- The `core` profile is now empty. It stays so a caller that names it doesn't hit "unknown profile".
- The history stays in git: the plugin can come back by re-adding the marketplace entry.
