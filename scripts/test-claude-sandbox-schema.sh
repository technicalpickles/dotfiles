#!/usr/bin/env bash
# The sandbox block of every claude/roles and claude/stacks file is checked against one list of
# known keys (scripts/check-claude-sandbox.sh), and claudeconfig.sh runs that check before it
# writes anything. This checks the checker on the real files and on bad fixtures, then runs
# claudeconfig.sh in a temporary home with a bad private overlay and expects it to stop with the
# existing settings untouched.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
check=scripts/check-claude-sandbox.sh

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0

bad() {
  echo "FAIL: $*" >&2
  fail=1
}

# expect_fail <name> <jsonc> <text the message must contain>...
expect_fail() {
  local name="$1" body="$2" out
  shift 2
  printf '%s\n' "$body" > "$tmp/$name.jsonc"
  if out=$("$check" "$tmp/$name.jsonc" 2>&1); then
    bad "$name: passed, expected a failure"
    return
  fi
  local want
  for want in "$tmp/$name.jsonc" "$@"; do
    grep -qF -- "$want" <<< "$out" || bad "$name: message lacks \"$want\": $out"
  done
}

# Real files pass as they are
"$check" claude/roles/*.jsonc claude/stacks/*.jsonc || bad "real role and stack files should pass"

# No sandbox, or an empty one
printf '{ "env": {} } // comment\n' > "$tmp/none.jsonc"
"$check" "$tmp/none.jsonc" || bad "a file with no sandbox should pass"
printf '{ "sandbox": {} }\n' > "$tmp/empty.jsonc"
"$check" "$tmp/empty.jsonc" || bad "an empty sandbox should pass"

expect_fail string-for-list '{ "sandbox": { "network": { "allowedDomains": "example.com" } } }' network.allowedDomains
expect_fail non-string-in-list '{ "sandbox": { "filesystem": { "allowWrite": ["/tmp", 5] } } }' filesystem.allowWrite
expect_fail string-for-bool '{ "sandbox": { "enabled": "true" } }' sandbox.enabled
expect_fail nested-string-for-bool '{ "sandbox": { "network": { "allowLocalBinding": "true" } } }' network.allowLocalBinding
expect_fail unknown-key '{ "sandbox": { "enabeld": true } }' sandbox.enabeld scripts/check-claude-sandbox.sh
expect_fail unknown-nested-key '{ "sandbox": { "network": { "allowedDomain": [] } } }' network.allowedDomain
expect_fail not-object '{ "sandbox": [] }' sandbox

# claudeconfig.sh stops before writing anything when a source file is bad. The private overlay is a
# role file, so it carries the bad sandbox without touching the repo.
home="$tmp/home"
mkdir -p "$home/.claude" "$home/.config/dotpickles/roles" "$tmp/bin"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/claude"
chmod +x "$tmp/bin/claude"
echo '{"existing":true}' > "$home/.claude/settings.json"
cp "$home/.claude/settings.json" "$tmp/settings.before"
echo '{ "sandbox": { "network": { "allowedDomains": "example.com" } } }' > "$home/.config/dotpickles/roles/home.jsonc"

if out=$(HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTPICKLES_ROLE=home PATH="$tmp/bin:$PATH" \
  ./claudeconfig.sh --skip-ssh-check 2>&1); then
  bad "claudeconfig.sh succeeded with a bad sandbox"
else
  grep -qF "home.jsonc: \"sandbox.network.allowedDomains\"" <<< "$out" || bad "claudeconfig.sh message lacks file and key: $out"
fi
cmp -s "$home/.claude/settings.json" "$tmp/settings.before" || bad "claudeconfig.sh changed settings.json"
[ ! -e "$home/.claude/settings.json.backup" ] || bad "claudeconfig.sh wrote a backup"
[ ! -e "$home/.claude/skills" ] || bad "claudeconfig.sh set up ~/.claude before validating"

[ "$fail" -eq 0 ] && echo "ok: sandbox config is checked against the known keys, and claudeconfig.sh stops on a bad one"
exit "$fail"
