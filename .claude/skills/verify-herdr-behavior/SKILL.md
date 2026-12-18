---
name: verify-herdr-behavior
description: Verify herdr desktop app mods, layouts and herdr-core config in an isolated lab window and core (`herdr-lab`), without touching the real window. Use after changing a mod under config/herdr-app/mods (herdr-nvim-palette), a herdr-app layout, or a core setting, or before saying one works. Pickleton's own mods have a skill that builds on this one (verify-pickleton-herdr-behavior).
---

# Verify herdr behavior

Never drive the real window (`~/.config/herdr-app`, the `default` core). `herdr-lab` is a second window with its own app home and core, so its spaces never show in the real one. It needs the sandbox off.

## Pick the scope, load only what it needs

1. **Loads** (seconds, always do this): `herdr-lab check <mod dir>...` runs `herdr-app check`, brings the lab up, shows each mod, and fails on any `WARN` or `ERROR` naming it in the lab's `app.log`. Catches bad imports, bad `mod.json`, load errors. Nothing else to read.
2. **Behaves in the lab:** `herdr-lab up --local`, `herdr-lab do ...` against the mod. Read [references/launch-and-doctor.md](references/launch-and-doctor.md) and [references/drive.md](references/drive.md), then the mod's feature file.
3. **Real app, by hand:** what the lab can't show (palette entries, anything needing another tool, layout host blocks). The mod's feature file says what to look at. Never automate the real window.

A mod with its own scenarios in another repo runs scopes 1 and 2 through that repo's skill, which calls `herdr-lab --mods <its dir>`.

## Read when

| You are                                                      | Read                                                               |
| ------------------------------------------------------------ | ------------------------------------------------------------------ |
| bringing the lab up, reading `app.log`, tearing down         | [references/launch-and-doctor.md](references/launch-and-doctor.md) |
| sending commands, hosting a mod, taking a shot               | [references/drive.md](references/drive.md)                         |
| seeing a result you can't explain (bad import, palette, XDG) | [references/gotchas.md](references/gotchas.md)                     |
| trying a herdr-core `config.toml` setting                    | [references/core-config.md](references/core-config.md)             |
| verifying a specific mod                                     | [features/README.md](features/README.md)                           |

## Evidence

Output of `herdr-lab check` and `log-scan` is the proof; for a visual, `herdr-lab shot <file>`. A new check has to fail against the old code first: reintroduce the bug, expect the FAIL lines, restore. Clean up with `herdr-lab down`.
