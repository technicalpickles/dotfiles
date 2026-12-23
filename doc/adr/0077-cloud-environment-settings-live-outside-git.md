# 77. The cloud environment's settings live outside git, so verify them

Date: 2026-12-20

## Status

Accepted

## Context

The cloud environment's setup script, network allowlist and variables live in the Claude account, not in this repo. A change to the repo can pass CI and still fail in the cloud, because a host was never allowed or an earlier setup result was reused. The setup result is cached. Round 3 of the first validation reused round 1's install, so the checkout was current while the installed state was stale. Changing the script text, including a comment, produced a fresh run in round 4 (inferred, not documented).

## Decision

- The setup script's first line is `# cache-bust: <UTC ISO8601>`. Change it to force a fresh run.
- The intended state is written here and in the `verify-claude-code-remote` skill's `references/runtime.md`: the setup script (`install.sh --yes --role claude-code-remote`), and the hosts the install needs (`mise.run`, `mise.jdx.dev`, `mise-versions.jdx.dev`, `mise-java.jdx.dev`, `tuf-repo-cdn.sigstore.dev`, `tuf-repo.github.com`, `downloads.sqlc.dev`, `dl.google.com`).
- A change to the install path is verified by starting a child session on the environment and reading its checks, not by running the install in the session that made the change. The `verify-claude-code-remote` skill is the procedure. Check 0 proves the run was fresh.
- Edits go through `update_environment`, which shows the user an approval card each time.

## Consequences

### Positive

- A green verification means a fresh microVM ran the current code.
- A blocked host shows up in the checks with the hostname.

### Negative

- Verification takes a child session and one to two minutes, and a cache-bust edit needs the user's approval.
- The environment can drift from the written state unless someone runs the check.
