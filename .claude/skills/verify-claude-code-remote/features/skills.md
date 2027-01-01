# Skills

`skills.sh` restores the skills named in `agents/.skill-lock.json` (42 entries from `mattpocock/skills` and `harbor-framework/harbor`).

## Sub-features

- `skills-restore` every locked skill is on disk.
- `skills-exclude` harbor's `create-adapter`, `publish`, `upload-parity-experiments` are not installed.
- `skills-lock-copy` on remote the lock is a copied file, so the tracked one stays clean.

## How to get to it (user POV)

- Run `ls ~/.agents/skills` in a cloud session, or look at the skill list.

## Driving it with the claude-code-remote tools

Preconditions: fresh child session.

- **Restore.** Check 6: count lock entries, compare with `ls ~/.agents/skills`, and test for the three harbor skills.
- **Lock.** Check 3: `test -L ~/.agents/.skill-lock.json` fails, and `git status --short` is empty.

## Gotchas

- Round 1 and 2 failed here: `npx skills add` read stdin inside a `jq | while read` loop and swallowed the remaining sources. The fix groups by source with `-s` flags and `< /dev/null`; `scripts/test-skills-restore.sh` covers it.
- The child's Skill tool listing is shorter than what's on disk (about 25 skills missing, probably a listing cap). Judge by the disk, not the tool list.
