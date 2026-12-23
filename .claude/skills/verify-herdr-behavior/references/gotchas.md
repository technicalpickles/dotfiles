# Gotchas

- A mod may import only what `~/.config/herdr-app/herdr.d.ts` exports (`focused()`, not `place()`). A bad import fails the load, not the command, so read `app.log`.
- A palette entry may only name its own mod's commands. `app.palette` is a toggle with no query argument and `do` can't type into it, so palette contents can't be asserted in the lab.
- The lab has no herdr-nvim (or any other tool you don't install into it), so a mod that forwards to one forwards into nothing there.
- The first-run welcome modal swallows commands; `up` pre-seeds `frame.welcomed` to skip it.
- Don't override XDG dirs for the lab: they leak into lab terminals and break mise, pt and gh. `HC_SESSION` alone isolates it (`herdr-lab-core-config` is the one exception).
- Write scripts in bash, not zsh (no word splitting of `$var`). No inline `VAR=value cmd`.
