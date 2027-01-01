#!/usr/bin/env bash
# Tests bin/claude-existing-helper-hook: adding a port picker to a repo that has
# one is denied with the helper's file and line; every other call gets nothing.
set -uo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/bin/claude-existing-helper-hook"
fail=0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for repo in has none; do
  mkdir -p "$tmp/$repo/scripts"
  git -C "$tmp/$repo" init -q
done
printf '%s\n' '# reserve_port FIRST FD: finds a port' 'reserve_port() {' '  :' '}' > "$tmp/has/scripts/stacks.sh"
# shellcheck disable=SC2016 # fixture code
echo '  candidate=$((20000 + RANDOM % 40000))' > "$tmp/has/scripts/fence-test"
printf '%s\n' 'def export_report(path):' '    pass' > "$tmp/none/report.py"
for repo in has none; do git -C "$tmp/$repo" add -A; done

write() { jq -cn --arg f "$1" --arg c "$2" '{tool_name: "Write", cwd: "/", tool_input: {file_path: $f, content: $c}}'; }
edit() { jq -cn --arg f "$1" --arg o "$2" --arg n "$3" '{tool_name: "Edit", cwd: "/", tool_input: {file_path: $f, old_string: $o, new_string: $n}}'; }
run() { jq -cn --arg d "$1" --arg c "$2" '{tool_name: "Bash", cwd: $d, tool_input: {command: $c}}'; }

expect_deny() {
  out=$("$hook" <<< "$2")
  if jq -e '.hookSpecificOutput | .permissionDecision == "deny" and (.permissionDecisionReason | contains("scripts/stacks.sh:2:"))' <<< "$out" > /dev/null 2>&1; then
    echo "ok   deny    $1"
  else
    echo "FAIL deny    $1 -> $out"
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

# shellcheck disable=SC2016 # code for the hook to read
{
  bash_picker='port=$((20000 + RANDOM % 12768))'
  other='delay=$((RANDOM % 10))'
}
py_picker=$'with socket.socket() as s:\n    s.bind(("127.0.0.1", 0))\n    return s.getsockname()[1]'

expect_deny 'new script with a random port' "$(write "$tmp/has/scripts/new" "$bash_picker")"
expect_deny 'new file in a directory that is not there yet' "$(write "$tmp/has/a/b/new" "$bash_picker")"
expect_deny 'edit that adds one' "$(edit "$tmp/has/scripts/other" 'port=8080' "$bash_picker")"
expect_deny 'Python bind to port 0' "$(write "$tmp/has/tests/conftest.py" "$py_picker")"
expect_deny 'Python randint' "$(write "$tmp/has/tests/conftest.py" 'port = random.randint(20000, 60000)')"
# How the 2026-12-31 one was really written: from another directory, by a script.
expect_deny 'script run after two cds' "$(run "$tmp" "cd $tmp/has && git status; cd scripts && python3 - <<'E'
s=s.replace(a,\"  candidate=\$((20000 + RANDOM % 12768))\\n\")
E")"

expect_silent 'repo with no helper' "$(write "$tmp/none/new.sh" "$bash_picker")"
expect_silent 'edit that keeps a picker' "$(edit "$tmp/has/scripts/fence-test" "$bash_picker # a" "$bash_picker # b")"
expect_silent 'rewrite of a file that has one' "$(write "$tmp/has/scripts/fence-test" "$bash_picker")"
expect_silent 'the helper itself' "$(write "$tmp/has/scripts/stacks.sh" "reserve_port() { $bash_picker; }")"
expect_silent 'a stated reason' "$(write "$tmp/has/scripts/new" "# own-port: runs where stacks.sh is not copied
$bash_picker")"
expect_silent 'random number that is no port' "$(write "$tmp/has/scripts/new" "$other")"
expect_silent 'server that binds port 0 itself' "$(write "$tmp/has/main.go" 'net.Listen("tcp", "127.0.0.1:0") // bind')"
expect_silent 'unrelated command' "$(run "$tmp/has" 'git status')"
expect_silent 'outside any repo' "$(run / "$bash_picker")"
expect_silent 'empty input' ''

exit $fail
