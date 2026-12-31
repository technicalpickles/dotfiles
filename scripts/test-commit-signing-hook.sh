#!/usr/bin/env bash
# Tests bin/claude-commit-signing-hook: commands that turn commit signing off
# are denied, everything else passes. Also checks the hook is wired in the
# home and work roles.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
hook="$root/bin/claude-commit-signing-hook"
fail=0

run() { jq -cn --arg c "$1" '{tool_input: {command: $c}}' | "$hook"; }

expect_deny() {
  out=$(run "$1")
  if jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | contains("claude/rules/commit-signing.md"))' <<< "$out" > /dev/null 2>&1; then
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

expect_silent_exit() {
  out=$(printf '%s' "$1" | "$hook")
  rc=$?
  if [ "$rc" = 0 ] && [ -z "$out" ]; then
    echo "ok   quiet $2"
  else
    echo "FAIL quiet $2 (rc=$rc, out=$out)"
    fail=1
  fi
}

# -c commit.gpgsign, any false-ish value, any case
expect_deny 'git -c commit.gpgsign=false commit -m x'
expect_deny 'git -c commit.gpgsign=FALSE commit -m x'
expect_deny 'git -c Commit.GpgSign=False commit -m x'
expect_deny 'git -c commit.gpgsign=no commit -m x'
expect_deny 'git -c commit.gpgsign=off commit -m x'
expect_deny 'git -c commit.gpgsign=0 commit -m x'
expect_deny 'git -c commit.gpgsign= commit -m x'
expect_deny 'git -c commit.gpgsign=false -C path commit -m x'
expect_deny 'git -C path -c user.name=a -c commit.gpgsign=false commit -m x'
expect_deny 'cd x && git -c commit.gpgsign=false commit -m x'

# --no-gpg-sign on each subcommand
for sub in commit merge rebase cherry-pick revert am; do
  expect_deny "git $sub --no-gpg-sign"
done
expect_deny 'git commit -m "msg" --no-gpg-sign'
expect_deny 'git commit --amend --no-edit --no-gpg-sign'
expect_deny 'git -C path commit --no-gpg-sign -m x'
expect_deny 'git --no-pager -C path commit -a --no-gpg-sign'
expect_deny 'cd x && git commit --no-gpg-sign -m x'
expect_deny 'git add -A; git commit --no-gpg-sign -m x'
expect_deny 'git add -A | cat && (git commit --no-gpg-sign -m x)'

# git config turning it off
expect_deny 'git config commit.gpgsign false'
expect_deny 'git config --global commit.gpgsign false'
expect_deny 'git config --global --type bool commit.gpgsign no'
expect_deny 'git config --local commit.gpgSign "OFF"'
expect_deny 'git config commit.gpgsign 0'
expect_deny 'git config --unset commit.gpgsign'
expect_deny 'git config --global --unset-all commit.gpgsign'
expect_deny 'git -C path config commit.gpgsign false'
expect_deny 'cd x && git config commit.gpgsign false'

# allowed
heredoc_msg=$'git commit -m "$(cat <<\'EOF\'\nStop passing -c commit.gpgsign=false\nand --no-gpg-sign.\nEOF\n)"'
expect_pass 'git commit -m "x"'
expect_pass 'git config --get commit.gpgsign'
expect_pass 'git config --global --get commit.gpgsign'
expect_pass 'git config commit.gpgsign'
expect_pass 'git config commit.gpgsign true'
expect_pass 'git config --global user.signingkey ABC123'
expect_pass 'git -c commit.gpgsign=true commit -m x'
expect_pass 'git -c commit.gpgsign commit -m x'
expect_pass 'git log --grep=gpgsign'
expect_pass 'git log --show-signature -1'
expect_pass 'grep -rn no-gpg-sign .'
expect_pass 'grep -rn commit.gpgsign=false .'
expect_pass 'git commit -m "never use --no-gpg-sign"'
expect_pass "git commit -m 'never use --no-gpg-sign'"
expect_pass 'git commit -m "--no-gpg-sign"'
expect_pass "$heredoc_msg"
expect_pass 'git commit -m "x" && git config commit.gpgsign true'
expect_pass 'cd x && git commit -m "x"'
expect_pass 'git cat-file -p HEAD | grep "BEGIN PGP"'
expect_pass 'echo done'

# bad input
expect_silent_exit 'not json' 'non-JSON input'
expect_silent_exit '' 'empty input'
expect_silent_exit '{}' 'no tool_input'
expect_silent_exit '{"tool_input":{}}' 'no command'
expect_silent_exit '{"tool_input":{"command":null}}' 'null command'

# wired in both roles, as a Bash PreToolUse hook
for role in home work; do
  if (
    cd "$root" || exit 1
    # shellcheck disable=SC1091
    source ./functions.sh > /dev/null 2>&1
    read_json "claude/roles/$role.jsonc" | jq -e '
      [.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[].command]
      | any(endswith("claude-commit-signing-hook"))' > /dev/null
  ); then
    echo "ok   wired $role.jsonc"
  else
    echo "FAIL wired $role.jsonc"
    fail=1
  fi
done

exit $fail
