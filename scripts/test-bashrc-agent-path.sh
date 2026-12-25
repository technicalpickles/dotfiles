#!/usr/bin/env bash
# A non-interactive bash that sources home/.bashrc finds mise's tools on the
# claude-code-remote role, and is left alone on every other role. Claude Code
# builds the PATH for cloud agents this way (#212).
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "$TEST_HOME"' EXIT

fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

shims="$TEST_HOME/.local/share/mise/shims"
mkdir -p "$TEST_HOME/.local/bin" "$TEST_HOME/.pickles/bin" "$shims" "$TEST_HOME/image"
for tool in "$TEST_HOME"/image/{node,renovate} "$TEST_HOME/.local/bin/uv" \
  "$shims"/{node,uv,renovate} "$TEST_HOME/.pickles/bin/renovate"; do
  printf '#!/bin/sh\n' > "$tool"
  chmod +x "$tool"
done
# Stands in for mise, so the test runs where mise isn't installed.
cat > "$TEST_HOME/.local/bin/mise" << EOF
#!/bin/sh
[ "\$*" = "activate bash --shims" ] && echo 'export PATH="$shims:\$PATH"'
EOF
chmod +x "$TEST_HOME/.local/bin/mise"

base_path="$TEST_HOME/.local/bin:$TEST_HOME/image:/usr/bin:/bin"

# in_shell <role> <command>: run it after sourcing .bashrc, as Claude Code does.
# $before is the PATH from before that, since a system bashrc can add to it.
in_shell() {
  env -i HOME="$TEST_HOME" PATH="$base_path" DOTPICKLES_ROLE="$1" \
    bash -c "before=\$PATH; source '$DIR/home/.bashrc' < /dev/null; $2"
}

expect() {
  local got
  got="$(in_shell claude-code-remote "command -v $1")"
  [ "$got" = "$2" ] || bad "claude-code-remote: $1 is '$got', expected '$2'"
}
expect node "$shims/node"
expect uv "$shims/uv"
expect renovate "$TEST_HOME/.pickles/bin/renovate"

for role in home work work-coder container coi-host; do
  in_shell "$role" '[ "$PATH" = "$before" ]' || bad "$role: sourcing .bashrc changed PATH"
done

[ "$fail" -eq 0 ] && echo "PASS: .bashrc agent PATH"
exit "$fail"
