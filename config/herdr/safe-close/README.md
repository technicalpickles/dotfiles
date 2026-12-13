# safe-close

herdr's `close_pane` and `close_tab` close immediately, and herdr has no
setting to confirm them (`ui.confirm_close` covers workspaces only; upstream
declined the request, see herdrdev/herdr#173, #1589, #4989). This plugin
rebinds those keys to actions that ask first when it matters:

- Every pane in the target is an idle shell: closes right away.
- Anything else in the foreground (agent, dev server, editor, ssh): popup
  listing what is running. `y` closes, `n` or Esc cancels, and every other key
  is ignored, so a stray keypress can't dismiss it either way.
- Last tab in a workspace: always asks, since closing it closes the workspace.

Vendored from [RodrigoEspinosa/herdr-safe-close](https://github.com/RodrigoEspinosa/herdr-safe-close)
at `b02f33b` (MIT, see `LICENSE`) so that every close keypress runs code we
control instead of whatever a third-party repo's latest commit is.

Local changes from upstream:

- Plugin id is `tds.safe-close`.
- The prompt only reacts to `y`, `n` and Esc. Upstream closes on Enter and
  cancels on any other key, so a reflexive Enter would close the pane and a
  stray key would dismiss the prompt. Arrow keys (Esc plus more bytes) are
  ignored rather than read as Esc.
- Picks a real `jq` binary (`/opt/homebrew/bin/jq` and friends) before falling
  back to `jq` on PATH. Through a mise shim each call cost ~200ms.
- Re-execs under Homebrew bash when run on macOS's bash 3.2, which can't do
  the fractional `read -t` needed to tell Esc from an arrow key. On bare 3.2
  any Esc cancels.
- Popup is one row taller so the key hints aren't clipped at the border.

## Wiring

`config/herdr/plugins.toml` links this directory (`local = "safe-close"`,
resolved relative to `config/herdr/`), and `config/herdr/config.toml` unbinds
`close_pane` / `close_tab` and binds `prefix+x` / `prefix+shift+x` to
`tds.safe-close.close-pane` / `tds.safe-close.close-tab`.

Requires `bash` and `jq`. Time from keypress to popup is dominated by herdr
itself (CLI calls plus spawning the popup pane), roughly 130 to 200ms.

## Known gaps

Only the keybindings are guarded. Mouse close, `herdr pane close` from a
script, and anything else that doesn't go through these two keys still
closes immediately.
