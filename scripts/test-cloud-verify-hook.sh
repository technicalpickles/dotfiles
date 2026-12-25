#!/usr/bin/env bash
# Tests bin/claude-cloud-verify-hook: a verification session needs a cache-bust
# since the last one. The first cases are the launches of 2026-12-25, where one
# tested a cached install.
set -uo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/bin/claude-cloud-verify-hook"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0

server=mcp__claude-code-remote
prompt='You are validating a fresh claude-code-remote cloud microVM. Run check-fresh.sh first.'

call() { # call ID TOOL INPUT_JSON
  jq -cn --arg id "$1" --arg name "${server}__$2" --argjson input "$3" \
    '{type: "assistant", message: {content: [{type: "tool_use", id: $id, name: $name, input: $input}]}}'
}
result() { # result ID IS_ERROR
  jq -cn --arg id "$1" --argjson e "$2" \
    '{type: "user", message: {content: [{type: "tool_result", tool_use_id: $id, is_error: $e}]}}'
}
session() { jq -cn --arg p "$1" '{prompt: $p}'; }
bust='{"setup_script": "# cache-bust: 2026-12-25T05:41:00Z"}'

expect() { # expect deny|pass DESCRIPTION PROMPT < transcript
  local out got=pass
  {
    echo '{"type":"user","message":{"content":"plain text turn"}}'
    cat
  } > "$tmp/t.jsonl"
  call now create_session "$(session "$3")" >> "$tmp/t.jsonl"
  out=$(jq -cn --arg t "$tmp/t.jsonl" --argjson i "$(session "$3")" \
    '{transcript_path: $t, tool_use_id: "now", tool_input: $i}' | "$hook")
  jq -e '.hookSpecificOutput.permissionDecision == "deny"' <<< "$out" > /dev/null 2>&1 && got=deny
  if [ "$got" = "$1" ]; then
    echo "ok   $1  $2"
  else
    echo "FAIL $1  $2 -> $out"
    fail=1
  fi
}

expect deny "first launch, no bust" "$prompt" < /dev/null
expect deny "second launch, no bust since the first" "$prompt" < <(
  call b1 update_environment "$bust"
  result b1 false
  call v1 create_session "$(session "$prompt")"
)
expect pass "launch after a bust" "$prompt" < <(
  call v1 create_session "$(session "$prompt")"
  call b1 update_environment "$bust"
  result b1 false
)
expect deny "the user declined the bust" "$prompt" < <(
  call b1 update_environment "$bust"
  result b1 true
)
expect deny "an allowlist edit is not a bust" "$prompt" < <(
  call b1 update_environment '{"add_allowed_hosts": ["example.com"]}'
  result b1 false
)
expect pass "a helper session busted another environment" "$prompt" < <(
  call h1 create_session "$(session 'Call update_environment to change the cache-bust line.')"
  result h1 false
)
expect pass "an unrelated session" "Fix the login bug" < /dev/null

exit "$fail"
