#!/usr/bin/env bash
# Tests bin/load-agent-ssh-keys waiting for Automic Vault's agent, which can
# come up after the job does at login. Everything it shells out to is faked,
# including sleep, so nothing waits and no real agent is touched.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

mkdir -p "$tmp/bin" "$tmp/path"
cp "$root/bin/load-agent-ssh-keys" "$tmp/bin/"

# fake <path> <body>
fake() {
  printf '#!/bin/bash\n%s\n' "$2" > "$1"
  chmod +x "$1"
}
fake "$tmp/path/uname" 'echo Darwin'
fake "$tmp/path/ssh" 'echo "identityagent $(cat "$HOME/agent")"'
fake "$tmp/path/ssh-add" 'exit 1'
fake "$tmp/path/sleep" 'echo "$1" >> "$HOME/sleeps"'
# AV serves the key once it has been asked $HOME/ready_after times.
fake "$tmp/bin/av-ssh-agent-holds-key" 'echo x >> "$HOME/asks"; [[ $(wc -l < "$HOME/asks") -gt $(cat "$HOME/ready_after") ]]'

# run <case> <agent socket> <asks before AV answers> <keys...>
run() {
  export HOME="$tmp/$1"
  local agent="$2" ready="$3" role
  shift 3
  for role in "$@"; do
    mkdir -p "$HOME/.ssh/agents/$role"
    echo "ssh-ed25519 AAAA $role" > "$HOME/.ssh/agents/$role/id_ed25519.pub"
  done
  echo "$agent" > "$HOME/agent"
  echo "$ready" > "$HOME/ready_after"
  out=$(PATH="$tmp/path:$PATH" SSH_AUTH_SOCK=/nonexistent "$tmp/bin/load-agent-ssh-keys" 2>&1)
  rc=$?
  waited=0
  [[ -f "$HOME/sleeps" ]] && waited=$(awk '{ s += $1 } END { print s }' "$HOME/sleeps")
}
av=/Users/x/.local/share/automic-vault/ssh-agent.sock

run comes-up "$av" 3 home
[[ $rc -eq 0 && "$out" == *"served by Automic Vault"* ]] || bad "comes-up: expected AV to serve it, got $rc: $out"
[[ $waited -eq 15 ]] || bad "comes-up: expected 15s of waiting, got $waited"

run never "$av" 999 home work
[[ $rc -eq 1 && "$out" == *"Automic Vault doesn't serve it"* ]] || bad "never: expected a failure, got $rc: $out"
[[ $waited -eq 60 ]] || bad "never: expected 60s for the whole run, got $waited"

run no-av /tmp/other-agent.sock 999 home
[[ $rc -eq 1 ]] || bad "no-av: expected a failure, got $rc: $out"
[[ $waited -eq 0 ]] || bad "no-av: a machine without AV must not wait, got ${waited}s"

[[ $fail -eq 0 ]] && echo "ok: load-agent-ssh-keys"
exit $fail
