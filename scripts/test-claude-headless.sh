#!/usr/bin/env bash
# Tests for bin/claude-headless using a stub in place of claude.
set -euo pipefail

if ! command -v tmux > /dev/null 2>&1; then
  echo "SKIP: tmux not installed"
  exit 0
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tool="$root/bin/claude-headless"
tmp="$(mktemp -d)"
# No kill-server: real nested runs share this tmux server, and the wrapper ends its own session.
trap 'rm -rf "$tmp"' EXIT

stub="$tmp/claude-stub"
cat > "$stub" << 'EOF'
#!/bin/bash
echo "poison=${CLAUDE_CODE_CHILD_SESSION:-unset}"
echo "argc=$#"
for a in "$@"; do echo "arg=[$a]"; done
exit 7
EOF
chmod +x "$stub"

fail=0
check() {
  if [ "$2" = "$3" ]; then echo "ok: $1"; else
    echo "FAIL: $1 (wanted '$3', got '$2')"
    fail=1
  fi
}

direct="$(CLAUDE_CODE_CHILD_SESSION=1 "$stub" a || true)"
check "control: a bare nested run sees the leaked env" "$(grep -c 'poison=1' <<< "$direct")" "1"

set +e
out="$(CLAUDE_CODE_CHILD_SESSION=1 CLAUDE_HEADLESS_BIN="$stub" "$tool" -p "two words" --flag='it'\''s' 2>&1)"
rc=$?
set -e

check "wrapper strips the leaked env" "$(grep -c 'poison=unset' <<< "$out")" "1"
check "wrapper passes args with spaces and quotes intact" "$(grep -c 'arg=\[two words\]' <<< "$out")" "1"
check "wrapper passes the quoted flag intact" "$(grep -c "arg=\[--flag=it's\]" <<< "$out")" "1"
check "wrapper propagates the exit code" "$rc" "7"

killed="$tmp/killed-stub"
printf '#!/bin/bash\ntmux kill-session\nsleep 5\n' > "$killed"
chmod +x "$killed"
set +e
start=$SECONDS
CLAUDE_HEADLESS_BIN="$killed" CLAUDE_HEADLESS_TIMEOUT=20 "$tool" -p hi > /dev/null 2>&1
rc=$?
set -e
check "a killed session exits 125" "$rc" "125"
check "a killed session is noticed before the timeout" "$((SECONDS - start < 10))" "1"

set +e
"$tool" > /dev/null 2>&1
no_args=$?
set -e
check "no arguments prints usage and exits 2" "$no_args" "2"

exit "$fail"
