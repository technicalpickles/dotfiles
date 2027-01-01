# 81. Pick the role from a file, then the local hostname

Date: 2026-12-30

## Status

Accepted. Amends [ADR 0035](0035-canonical-dotpickles-role-names.md), [ADR 0040](0040-claude-code-remote-role.md) and [ADR 0058](0058-work-coder-role.md), whose detection order ended in a hostname check.

## Context

The role check treated any `hostname` starting with `josh-nichols-` as `work`. On macOS with no `HostName` set, `hostname` falls back to a reverse DNS lookup of the machine's address, and a router held a stale PTR record from an older device. Three home machines came up as `work`, with the wrong git identity and sandbox config. The check is written out in `functions.sh`, `home/.zshenv`, `home/.bashrc` and `config/fish/conf.d/dotpickles-role.fish`, and they have to agree.

## Decision

An explicit setting wins, and the name is only a fallback.

- `~/.config/dotpickles-role` holds the role on one line. A missing, empty or unknown value is ignored without output, because these files run in every shell. The known values are the detected roles: `home`, `work`, `work-coder`, `container`, `claude-code-remote`.
- Order: `claude-code-remote`, `work-coder`, `container` (all from the environment, as before), then the file, then the name check, then `home`. How each place treats a `DOTPICKLES_ROLE` that is already set is unchanged.
- The name check no longer trusts reverse DNS. Where `scutil` exists (macOS; on `PATH`, or else at `/usr/sbin/scutil`, since LaunchAgents run without `/usr/sbin` on `PATH`) it reads `scutil --get LocalHostName`; elsewhere it reads what it did before (`hostnamectl hostname`, then `hostname`, in `functions.sh`; `hostname` in the shells).
- `install.sh --role home` and `--role work` write the file. Without `--role`, or with any other value, nothing is written.
- `scripts/test-dotpickles-role.sh` runs all four places against stub `hostname` and `scutil` in a temporary home. `DOTPICKLES_SCUTIL` overrides the `/usr/sbin/scutil` fallback path; the test uses it to stand in for a Mac without `/usr/sbin` on `PATH`, and for Linux.

The file is read with the shell's own `read`, and `scutil` runs only when the file didn't settle it, so a shell start costs no extra process when the file is there and one when it isn't, the same as `hostname` did.

## Consequences

- A machine whose name misleads can be pinned with one line, and a reinstall with `--role` pins it.
- A machine with no file and no `LocalHostName` (or no `scutil` and a `hostname` that doesn't match) is `home`.
- The file outlives a rename: a machine moved from work to home keeps its role until the file is changed or removed.
- Where `scutil` is absent the check still trusts `hostname`. That is the Linux behaviour as before.
