#!/usr/bin/env bash
# Tests that bin/ccusage-refresh finds mise's npx on a launchd-like PATH, and
# says why when it fails, and that claude-spend-today can read the result.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

export HOME="$tmp/home"
shims="$HOME/.local/share/mise/shims"
cache="$HOME/.claude/powerline/usage"
mkdir -p "$shims"

# fake_npx <body>
fake_npx() {
  printf '#!/bin/sh\n%s\n' "$1" > "$shims/npx"
  chmod +x "$shims/npx"
}
refresh() {
  err=$(PATH=/usr/bin:/bin "$root/bin/ccusage-refresh" 2>&1 > /dev/null)
  rc=$?
}

# The script also needs jq: /usr/bin has it on macOS and GitHub's ubuntu runners.
fake_npx "echo '{\"daily\":[]}'"
refresh
[[ $rc -eq 0 ]] || bad "expected success with npx only in mise's shims, got $rc: $err"
[[ "$(cat "$cache/ccusage-daily.json")" == '{"daily":[]}' ]] || bad "cache not written"

fake_npx 'echo "npm error network unreachable" >&2; exit 1'
refresh
[[ $rc -eq 1 ]] || bad "expected exit 1, got $rc"
[[ "$err" == *"npm error network unreachable"* ]] || bad "npx's error should reach stderr, got: $err"
grep -q "npm error network unreachable" "$cache/ccusage-refresh.log" || bad "npx's error should be logged"
[[ "$(cat "$cache/ccusage-daily.json")" == '{"daily":[]}' ]] || bad "a failed run must keep the old cache"

# ccusage names the day "period" now, "date" before. Either has to reach the display.
for field in period date; do
  fake_npx "echo '{\"daily\":[{\"$field\":\"$(date +%Y-%m-%d)\",\"totalCost\":7.12,\"totalTokens\":10}]}'"
  refresh
  shown=$("$root/bin/claude-spend-today")
  [[ "$shown" == '$7.12' ]] || bad "expected \$7.12 from a .$field entry, got: $shown"
done

[[ $fail -eq 0 ]] && echo "ok: ccusage-refresh"
exit $fail
