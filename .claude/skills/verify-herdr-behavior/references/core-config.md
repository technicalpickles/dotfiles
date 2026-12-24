# Trying a herdr-core setting in the lab

hc reads one `config.toml` (`$XDG_CONFIG_HOME/herdr-core/`) for every core; `HC_SESSION` only splits state. To try a core setting without touching the real core:

```
herdr-lab-core-config on <file.toml>   # ~/.config of symlinks, private herdr-core/
herdr-lab up --local                   # the lab exports XDG_CONFIG_HOME while it exists
...
herdr-lab down
herdr-lab-core-config off
```

The farm keeps mise, gh, fish and claude working in lab terminals (checked: `mise --version`, `gh auth status`, `claude --version`, and `hc server status` in a lab terminal answers the lab core). The holder that spawns terminals carries `XDG_CONFIG_HOME`; the launchd core process itself shows a bare env, which is fine. Any `hc` call through `herdr-lab hc` starts the lab core, so turn the config `on` before the first one.
