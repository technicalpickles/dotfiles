## Nested Claude: Run It Through `claude-headless`

To run `claude` from inside a session (headless `-p`, plugin tests, `--plugin-dir` checks), run `bin/claude-headless <claude args>` with `dangerouslyDisableSandbox: true`. Don't call `claude` directly.

**Why:** a bare nested `claude` fails two ways. Sandboxed, it dies with `sandbox_apply: Operation not permitted` or EPERM on `~/.claude/plugins/data/*` and `~/.cache`. Unsandboxed but inheriting the parent's env, it still fails because the sandbox and child-session vars leak in. Seen 2026-12-15: a headless run couldn't run bats, and a hook's data dir mkdir hit EPERM.

**How to apply:**

- The wrapper starts a detached tmux session with `env -i HOME PATH USER TERM`, waits, prints the output and passes the exit code through. Exit 3 means you're still sandboxed: re-run with the sandbox off.
- `CLAUDE_HEADLESS_TIMEOUT` (default 600s) bounds the wait.
- Enforced by `scripts/test-claude-headless.sh` (CI), not by a hook. Bare `claude -p` works on roles with the sandbox off, so blocking it would false-positive.
