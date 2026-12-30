#!/usr/bin/env bash
# Tests that bin/check-agent-ssh-key's home-role identity check accepts only the agent key as the
# whole `ssh -G` identity list. ssh is stubbed and HOME is a temp dir: no network, no real agent.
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
mkdir -p "$HOME" "$tmp/path"
KEY_PATH="$HOME/.ssh/agents/home/id_ed25519"

# The script can't be sourced (it dies off macOS and runs every check), so load just the function.
eval "$(sed -n '/^sole_identity_is() {/,/^}/p' "$root/bin/check-agent-ssh-key")"

# resolved_ids <ssh -G output>: the same extraction the script does.
cat > "$tmp/path/ssh" << 'STUB'
#!/bin/bash
cat "$HOME/ssh-G"
STUB
chmod +x "$tmp/path/ssh"

# check <name> <want pass|fail> <ssh -G identityfile lines...>
check() {
  local name="$1" want="$2" got=fail ids
  shift 2
  printf '%s\n' "hostname github.com" "$@" "identitiesonly yes" > "$HOME/ssh-G"
  ids=$(PATH="$tmp/path:$PATH" ssh -G git@github.com | awk '/^identityfile /{print $2}')
  sole_identity_is "$ids" "$KEY_PATH" && got=pass
  [[ "$got" == "$want" ]] || bad "$name: wanted $want, got $got (ids: ${ids//$'\n'/, })"
}

check "agent key only" pass "identityfile $KEY_PATH"
check "agent key only, ~/ form" pass "identityfile ~/.ssh/agents/home/id_ed25519"
check "agent key plus personal key" fail "identityfile $KEY_PATH" "identityfile $HOME/.ssh/id_ed25519"
check "personal key plus agent key" fail "identityfile $HOME/.ssh/id_ed25519" "identityfile $KEY_PATH"
check "other key only" fail "identityfile $HOME/.ssh/id_ed25519"
check "key path as a prefix" fail "identityfile $KEY_PATH.bak"
check "no identities" fail
check "none plus agent key" pass "identityfile none" "identityfile $KEY_PATH"
check "none, agent key plus personal key" fail "identityfile none" "identityfile $KEY_PATH" "identityfile $HOME/.ssh/id_ed25519"
check "none only" fail "identityfile none"

exit "$fail"
