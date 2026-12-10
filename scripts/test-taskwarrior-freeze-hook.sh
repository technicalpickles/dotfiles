#!/usr/bin/env bash
# Tests bin/claude-taskwarrior-freeze-hook: taskwarrior writes are denied,
# reads and sync pass through.
set -uo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/bin/claude-taskwarrior-freeze-hook"
fail=0

run() { jq -cn --arg c "$1" '{tool_input: {command: $c}}' | "$hook"; }

expect_deny() {
  if run "$1" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' > /dev/null 2>&1; then
    echo "ok   deny  $1"
  else
    echo "FAIL deny  $1"
    fail=1
  fi
}

expect_pass() {
  out=$(run "$1")
  if [ -z "$out" ]; then
    echo "ok   pass  $1"
  else
    echo "FAIL pass  $1 -> $out"
    fail=1
  fi
}

expect_deny 'task add "write the thing" project:dotfiles'
expect_deny 'task 41bf3340 done'
expect_deny 'task 12 modify +urgent'
expect_deny 'task 41bf3340-db4e-4bbb-be10-65821b319268 annotate "note"'
expect_deny 'task rc.confirmation=off 12 delete'
expect_deny 'cd ~/github.com && task 3 start'
expect_deny 'task export | jq . ; task 5 done'
expect_deny 'task import /tmp/tasks.json'
expect_deny 'task undo'

expect_pass 'task export'
expect_pass 'task status:pending project:dotfiles export'
expect_pass 'task 41bf3340 info'
expect_pass 'task _get 41bf3340.status'
expect_pass 'task list'
expect_pass 'task next'
expect_pass 'task sync'
expect_pass 'task status:completed export | jq length'
expect_pass 'git commit -m "task add docs"'
expect_pass 'echo done'

exit $fail
