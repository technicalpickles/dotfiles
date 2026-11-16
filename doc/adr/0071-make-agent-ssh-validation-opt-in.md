# 71. Make agent SSH validation opt-in

Date: 2026-11-16

## Status

Accepted

Supersedes [ADR 0037](0037-validate-agent-ssh-identity-in-claudeconfig.md).

## Context

[ADR 0037](0037-validate-agent-ssh-identity-in-claudeconfig.md) ran `bin/check-agent-ssh-key` at the end of every `claudeconfig.sh` and exited non-zero when it failed. The check makes live calls (GitHub key registration, SSH auth, per-org SSO) and took 14 seconds in a run on 2026-11-16.

Most runs of `claudeconfig.sh` follow a config edit, where the key did not change. Meanwhile the check got in the way of every run where the key was not ready yet: fresh machines, offline runs, `setup-agent-ssh-key` step 4, and Linux, where it aborted `install.sh` and `coder dotfiles` (bean `gt-an6a`). The `--skip-ssh-check` flag and `SKIP_SSH_CHECK=1` existed only to get around it.

## Decision

`claudeconfig.sh` skips the check by default. For a role with an agent identity it prints a one-line hint instead. `--check-ssh` (or `CHECK_SSH=1`) runs the check with the ADR 0037 behavior: apply completes first, then a failure exits 1.

`--skip-ssh-check` and `SKIP_SSH_CHECK` are removed. The flag now fails as an unknown argument, and the environment variable is ignored, so `coder dotfiles` setups that still set it keep working.

## Consequences

Routine runs are about 14 seconds faster and no longer fail on key problems.

Nothing re-validates the key on every run, which was the point of ADR 0037. The hint keeps the check visible, and `./claudeconfig.sh --check-ssh` is the thing to run after touching keys or SSO.
