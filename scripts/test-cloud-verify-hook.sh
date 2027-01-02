#!/usr/bin/env bash
# Tests bin/claude-cloud-verify-hook: a verification session needs a cache-bust
# since the last one. On 2026-12-25 one was started without, and tested a cached
# install.
set -uo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/bin/claude-cloud-verify-hook"
XDG_STATE_HOME="$(mktemp -d)"
export XDG_STATE_HOME
trap 'rm -rf "$XDG_STATE_HOME"' EXIT
fail=0

run() { # run EVENT TOOL INPUT_JSON [SESSION]
  jq -cn --arg e "$1" --arg t "mcp__claude-code-remote__$2" --argjson i "$3" --arg s "${4:-s1}" \
    '{hook_event_name: $e, session_id: $s, tool_name: $t, tool_input: $i}' | "$hook"
}
verify='{"prompt": "You are validating a fresh VM. Run check-fresh.sh first."}'
helper='{"prompt": "Call update_environment to change the cache-bust line."}'
bust='{"setup_script": "# cache-bust: 2026-12-25T05:41:00Z"}'

expect() { # expect deny|pass DESCRIPTION INPUT_JSON [SESSION]
  local out got=pass
  out=$(run PreToolUse create_session "$3" "${4:-s1}")
  jq -e '.hookSpecificOutput.permissionDecision == "deny"' <<< "$out" > /dev/null 2>&1 && got=deny
  if [ "$got" = "$1" ]; then
    echo "ok   $1  $2"
  else
    echo "FAIL $1  $2 -> $out"
    fail=1
  fi
}

expect deny "first launch, no bust" "$verify"
expect pass "an unrelated session" '{"prompt": "Fix the login bug"}'
run PostToolUse update_environment '{"add_allowed_hosts": ["example.com"]}'
expect deny "an allowlist edit is not a bust" "$verify"
run PreToolUse update_environment "$bust"
expect deny "a bust that didn't go through" "$verify"
run PostToolUse update_environment "$bust"
expect deny "another session's bust" "$verify" s2
expect pass "launch after a bust" "$verify"
run PostToolUse create_session "$verify"
expect deny "second launch on the same bust" "$verify"
run PostToolUse create_session "$helper"
expect pass "a helper session busted another environment" "$verify"

out=$(run PreToolUse create_environment '{"name": "x"}' s3)
if jq -e '.hookSpecificOutput.permissionDecision == "deny"' <<< "$out" > /dev/null 2>&1; then
  echo "ok   deny  first create_environment"
else
  echo "FAIL deny  first create_environment -> $out"
  fail=1
fi
out=$(run PreToolUse create_environment '{"name": "x"}' s3)
if [ -z "$out" ]; then
  echo "ok   pass  second create_environment"
else
  echo "FAIL pass  second create_environment -> $out"
  fail=1
fi

exit "$fail"
