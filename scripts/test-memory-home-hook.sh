#!/usr/bin/env bash
# Tests bin/claude-memory-home-hook: saving a correction to auto-memory gets a
# pointer to wider homes; every other call gets nothing.
set -uo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/bin/claude-memory-home-hook"
fail=0

mem='/Users/me/.claude/projects/-Users-me-github-com/memory'
feedback=$'---\nname: draft-means-draft-pr\nmetadata:\n  type: feedback\n---\n\nPush and open the PR as a draft.'
project=$'---\nname: skift-specs\nmetadata:\n  type: project\n---\n\nThis replaced earlier feedback.'

file_call() { jq -cn --arg t "$1" --arg f "$2" --arg c "$3" '{tool_name: $t, tool_input: {file_path: $f, content: $c}}'; }
bash_call() { jq -cn --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}'; }

expect_nudge() {
  if "$hook" <<< "$2" | jq -e '.hookSpecificOutput | (.additionalContext | contains("-Users-me-github-com")) and (has("permissionDecision") | not)' > /dev/null 2>&1; then
    echo "ok   nudge   $1"
  else
    echo "FAIL nudge   $1"
    fail=1
  fi
}

expect_silent() {
  out=$("$hook" <<< "$2")
  if [ -z "$out" ]; then
    echo "ok   silent  $1"
  else
    echo "FAIL silent  $1 -> $out"
    fail=1
  fi
}

expect_nudge 'Write of a feedback memory' "$(file_call Write "$mem/draft-means-draft-pr.md" "$feedback")"
expect_nudge 'content before path in the JSON' "$(jq -cn --arg f "$mem/no-gh-polling.md" --arg c "$feedback" '{tool_name: "Write", tool_input: {content: $c, file_path: $f}}')"
# How the 2026-12-23 "draft" correction was really saved.
expect_nudge 'script that writes a feedback memory' "$(bash_call "python3 - <<'E'
M='$mem/'
open(M+'draft-means-draft-pr.md','w').write('''$feedback''')
E")"

expect_silent 'project memory that mentions feedback' "$(file_call Write "$mem/skift-specs.md" "$project")"
expect_silent 'feedback type outside memory' "$(file_call Write /tmp/notes.md "$feedback")"
expect_silent 'reading feedback memories' "$(bash_call "grep -l 'type: feedback' $mem/*.md")"
expect_silent 'unrelated command' "$(bash_call 'git status')"
expect_silent 'empty input' ''

exit $fail
