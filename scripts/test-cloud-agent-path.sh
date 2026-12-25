#!/usr/bin/env bash
# Runs the claude-code-remote role's SessionStart hooks and checks that a shell
# reading $CLAUDE_ENV_FILE afterwards finds mise's tools before the cloud image's
# (#212). Whether Claude Code still reads that file is check 11 in the
# verify-claude-code-remote skill, which needs a real cloud session.
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$DIR/functions.sh"

TEST_HOME="$(mktemp -d)"
trap 'rm -rf "$TEST_HOME"' EXIT

shims="$TEST_HOME/.local/share/mise/shims"
wrappers="$TEST_HOME/.pickles/bin"
image="$TEST_HOME/image"
mkdir -p "$TEST_HOME/.local/bin" "$wrappers" "$shims" "$image"
for tool in "$image"/{node,renovate} "$TEST_HOME/.local/bin/uv" \
  "$shims"/{node,uv,renovate} "$wrappers/renovate"; do
  printf '#!/bin/sh\n' > "$tool"
  chmod +x "$tool"
done

read_json "$DIR/claude/roles/claude-code-remote.jsonc" \
  | jq -r '.hooks.SessionStart[]?.hooks[].command' > "$TEST_HOME/hooks.sh"

in_env() {
  env -i HOME="$TEST_HOME" CLAUDE_ENV_FILE="$TEST_HOME/env.sh" \
    PATH="$TEST_HOME/.local/bin:$image:/usr/bin:/bin" bash -c "$1"
}
: > "$TEST_HOME/env.sh"
in_env "source '$TEST_HOME/hooks.sh'"

fail=0
expect() {
  local got
  got="$(in_env "source '$TEST_HOME/env.sh'; command -v $1")"
  if [ "$got" != "$2" ]; then
    echo "FAIL: $1 is '$got', expected '$2'"
    fail=1
  fi
}
expect node "$shims/node"
expect uv "$shims/uv"
expect renovate "$wrappers/renovate"

[ "$fail" -eq 0 ] && echo "PASS: cloud agent PATH"
exit "$fail"
