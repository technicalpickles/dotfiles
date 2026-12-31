# 74. Bootstrap cloud sessions with install.sh --role

Date: 2026-12-20

## Status

Accepted

Amends [ADR 0040](0040-claude-code-remote-role.md), which made `claudeconfig.sh` alone the cloud bootstrap.

## Context

A cloud session (Claude Code on the web) runs in a fresh Firecracker microVM. The environment's setup script runs once per build, then Claude starts. ADR 0040 ran `claudeconfig.sh` alone. That left the toolchain, the skill restore and the mise tool sets out of the cloud, and every cloud session started a different, hand-fixed machine. Running the whole `install.sh` fixed that but pulled in what a headless microVM can't use.

## Decision

The setup script runs `./install.sh --yes --role claude-code-remote`.

- `--role NAME` (or `--role=NAME`) sets the role without relying on detection.
- On that role `install.sh` bootstraps mise from the GitHub release when missing. It downloads `mise.run` to a file and runs it with `MISE_VERSION` pinned and `MISE_INSTALL_FROM_GITHUB=1`, because the version index host is not always allowed and `curl | sh` is denied in auto mode.
- The terminal-UI scripts (`tmux.sh`, `fish.sh`, `bash.sh`, `herdr.sh`, `prime.sh`) are skipped, since nobody sits at a terminal. `skills.sh` still runs.
- No per-repo `mise install` runs in the setup script. Other repos build tools from source (`cargo-nextest`, `sqlx-cli`, `gremlins`), which is slow, and each repo manages itself.

## Consequences

### Positive

- One entry point. A cloud session gets the same tools, skills and Claude config every build.
- The role flag works anywhere, so other roles can be tried without faking their detection.

### Negative

- A setup run takes about 50 seconds.
- The pinned mise version needs bumping by hand.
- Every host the install touches must be on the environment's allowlist ([ADR 0077](0077-cloud-environment-settings-live-outside-git.md)).
