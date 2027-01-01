# Driving the lab

Never use pointer or key automation. `herdr-lab do <command> [json]`:

- `mod.open {"name":"<mod>"}` shows a mod. A `"place": "none"` mod has no `<mod>.<command>` until something shows it: `mod.open` in the lab, a zero-size host block in the layout in the real app. Before that, `do` says `unknown command ... need the mod loaded`.
- `<mod>.<command>` reaches every shown copy, so close an overlay copy before driving a tab copy.
- `overlay.close` can report ok without closing a popup. Toggle with `mod.open`.
- `space.close {"id":..., "confirmed":true}`, `tab.close {...}`. Spaces and ids: `herdr-lab ls`.
- `herdr-lab shot <file>` saves the window frame. Right after `mod.open` it can catch a popup before its async load finishes; poll the mod's own state instead.
- `herdr-lab-seed` fills the lab with fake agents. `herdr-lab-core-config on <config.toml>` gives the lab core its own `config.toml`; see [core-config.md](core-config.md).
