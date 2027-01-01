## Nested Claude: Run It Through `claude-headless`

To run `claude` from inside a session (headless `-p`, plugin tests, `--plugin-dir` checks), run `~/.pickles/bin/claude-headless <claude args>` with `dangerouslyDisableSandbox: true`. Don't call `claude` directly.

**Why:** a bare nested `claude` fails two ways. Sandboxed, it dies with `sandbox_apply: Operation not permitted` or EPERM on `~/.claude/plugins/data/*` and `~/.cache`. Unsandboxed but inheriting the parent's env, it still fails because the sandbox and child-session vars leak in.

**How to apply:** the wrapper gives the run a clean env, prints its output and passes the exit code through. Where a repo's docs show a bare `claude -p`, use the wrapper in its place.
