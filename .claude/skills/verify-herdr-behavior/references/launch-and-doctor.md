# Launch, doctor, cleanup

## Launch

Sandbox off (`dangerouslyDisableSandbox`: Metal, launchd, app-home writes). `herdr-lab up` brings its window forward and takes keyboard focus, so tell the user first.

```
herdr-lab --mods <dir of mods> up --local     # --mods links every mod under <dir>; --local: no remote machines
```

Ready means `up` printed `{"space": ..., "errors": []}`. `HERDR_LAB_MACHINES` (a space-separated list) adds remote machines when `--local` is left off. A lab core left from an earlier run can keep remote machines connected, so use `up --local` when you want none.

## Doctor

`herdr-lab status | jq .errors` shows load errors in the current layout only. Runtime failures (a mod that fails to load, `unknown command "<mod>.<cmd>"`) go to a toast and to `~/.local/state/herdr-lab/app.log`, which `up` truncates on each start. After every drive:

```
herdr-lab log-scan <mod name or ERE>        # prints WARN/ERROR lines, exits 1 if any
```

## Cleanup

`herdr-lab down`. After a crash it is safe to repeat; `herdr-lab ls` shows what is left. Never `pkill herdr`: the real window runs the same binary.
