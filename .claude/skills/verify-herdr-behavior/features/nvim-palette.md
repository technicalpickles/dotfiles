# nvim palette

`herdr-nvim-palette` (`config/herdr-app/mods/herdr-nvim-palette`) puts herdr-nvim's key-only actions in the command palette: pick a file, reveal it in the tree, toggle the sidebar, toggle source/preview. It forwards each to herdr-nvim (`herdr-nvim.pick`, `herdr-nvim.reveal`, `mod.open herdr-nvim`, `herdr-nvim.swap`).

## Sub-features

- `palette-pick` runs `herdr-nvim.pick` (fuzzy file picker).
- `palette-reveal` runs `herdr-nvim.reveal` (current file in the tree).
- `palette-sidebar` opens the `herdr-nvim` mod, same as `cmd-e`.
- `palette-preview` swaps the focused tab between nvim and the rendered preview.

## How to get to it (user POV)

- Open the command palette (shift-cmd-P) and type `nvim`. Entries: Pick file in nvim, Reveal file in nvim tree, Toggle nvim sidebar, Toggle nvim source/preview.

## Driving it

Scope 1, loads: `herdr-lab check config/herdr-app/mods/herdr-nvim-palette`. Passes only if `herdr-app check` is clean and `app.log` has no warning naming the mod.

Scope 2, in the lab: `herdr-lab up --local`, `herdr-lab do mod.open '{"name":"herdr-nvim-palette"}'`, wait about 2 seconds, then `herdr-lab do herdr-nvim-palette.pick` (and `reveal`, `sidebar`, `preview`). Each returns `{"ok": true}`; before hosting each returns `unknown command ... need the mod loaded`. This proves hosting and that the mod takes its commands, nothing more (no herdr-nvim in the lab).

Scope 3, real app, by hand: open the palette and confirm the four titles. Open a markdown file in nvim, pick Toggle nvim source/preview: the tab shows the rendered preview, and again to get nvim back.

## Gotchas

- The real app needs the `herdr-nvim-palette-host` block in `config/herdr-app/layouts/main-copy.json`; without it the entries show but fail with `unknown command`.
- `symlinks.sh` links each `config/herdr-app/mods/<name>` into `~/.config/herdr-app/mods`. Editing a mod file edits the live real app (hot reload), so scope 1 runs first.
