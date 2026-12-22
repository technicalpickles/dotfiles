#!/usr/bin/env bash
# Tests bin/slacrawl-sync against a fake HOME, slacrawl and node. The script
# builds its own PATH starting at $HOME/.local/share/mise/shims, so the fakes
# go there.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail=0
bad() {
  echo "FAIL: $case_name: $*"
  fail=1
}

# A fresh HOME with Slack state, healthy tools and an empty sync record.
new_case() {
  case_name="$1"
  export HOME="$tmp/$case_name"
  shims="$HOME/.local/share/mise/shims"
  blob="$HOME/Library/Application Support/Slack/IndexedDB/team.blob/1"
  stamp="$HOME/.slacrawl/last-sync-fingerprint"
  mkdir -p "$shims" "$(dirname "$blob")" "$HOME/.slacrawl"
  echo "one" > "$blob"

  printf '#!/bin/sh\necho v24.0.0\n' > "$shims/node"
  # doctor prints $HOME/before until a sync has run, then $HOME/after.
  cat > "$shims/slacrawl" << 'SH'
#!/usr/bin/env bash
case "$*" in
  --version) echo "slacrawl fake" ;;
  "--json doctor")
    if [[ -e "$HOME/did-sync" ]]; then cat "$HOME/after"; else cat "$HOME/before"; fi
    ;;
  "--no-color sync --source wiretap")
    echo sync >> "$HOME/syncs"
    touch "$HOME/did-sync"
    if [[ -e "$HOME/sync-fails" ]]; then
      echo "boom: database is locked"
      exit 1
    fi
    echo "workspaces=7 messages=100"
    ;;
  *)
    echo "fake slacrawl: unexpected arguments: $*" >&2
    exit 2
    ;;
esac
SH
  # The script uses BSD stat; GNU stat spells the same thing differently.
  if [[ "$(uname)" != Darwin ]]; then
    printf '#!/bin/sh\nshift 2\nexec /usr/bin/stat -c "%%n %%s %%Y" "$@"\n' > "$shims/stat"
  fi
  chmod +x "$shims"/*
  doctor_says before 7 7 0 100
  doctor_says after 7 7 0 100
}

# doctor_says <before|after> <candidates> <decoded> <failures> <messages>
doctor_says() {
  printf '{"desktop_source":{"indexeddb":{"candidate_count":%s,"decoded_blob_count":%s,"decode_failure_count":%s}},"status":{"messages":%s}}\n' \
    "$2" "$3" "$4" "$5" > "$HOME/$1"
}

run() {
  rm -f "$HOME/did-sync"
  out=$("$root/bin/slacrawl-sync" "$@" 2> "$HOME/stderr")
  rc=$?
  err=$(cat "$HOME/stderr")
}

syncs() {
  if [[ -f "$HOME/syncs" ]]; then wc -l < "$HOME/syncs" | tr -d ' '; else echo 0; fi
}

expect() {
  local want_rc="$1" want_syncs="$2"
  [[ $rc -eq $want_rc ]] || bad "expected exit $want_rc, got $rc: $out $err"
  [[ "$(syncs)" == "$want_syncs" ]] || bad "expected $want_syncs syncs, got $(syncs)"
}

new_case sync-skip-force
run
expect 0 1
[[ "$out" == *"synced:"*"messages=100"* ]] || bad "expected the synced line, got: $out"
[[ -z "$err" ]] || bad "a healthy sync should be quiet on stderr: $err"
run
expect 0 1
[[ "$out" == *"skipped:"* ]] || bad "expected a skip, got: $out"
run --force
expect 0 2
echo "two, longer" > "$blob"
run
expect 0 3

new_case failed-sync
touch "$HOME/sync-fails"
run
expect 1 1
[[ "$err" == *"sync failed"* && "$err" == *"boom: database is locked"* ]] || bad "expected slacrawl's output, got: $err"
[[ ! -e "$stamp" ]] || bad "a failed sync must not be remembered"
rm "$HOME/sync-fails"
run
expect 0 2

# A shim that exists but has no version to run, which is what mise leaves behind.
for tool in slacrawl node; do
  new_case "missing-$tool"
  printf '#!/bin/sh\nexit 127\n' > "$shims/$tool"
  run
  expect 1 0
  [[ "$err" == *"$tool isn't runnable"* ]] || bad "expected the $tool error, got: $err"
done

# warns <case> <message> <candidates> <decoded> <failures> <messages>
warns() {
  new_case "$1"
  local message="$2"
  shift 2
  doctor_says after "$@"
  run
  expect 3 1
  [[ "$err" == *"warning: $message"* ]] || bad "expected 'warning: $message', got: $err"
  [[ ! -e "$stamp" ]] || bad "a warned run must not be remembered"
  run
  expect 3 2
}

warns short-decode "decoded only 6 of 7 message blobs" 7 6 0 100
warns decode-failures "failed to decode 2 message blobs" 7 7 2 100
warns no-candidates "found no message blobs" 0 0 0 100
new_case no-messages
doctor_says before 7 7 0 0
doctor_says after 7 7 0 0
run
expect 3 1
[[ "$err" == *"warning: the archive has no messages"* ]] || bad "expected the empty archive warning, got: $err"

new_case fewer-messages
doctor_says after 7 7 0 99
run
expect 3 1
[[ "$err" == *"warning: the archive went from 100 messages to 99"* ]] || bad "expected the shrink warning, got: $err"
[[ ! -e "$stamp" ]] || bad "a warned run must not be remembered"

for side in before after; do
  for garbage in 'not json' '{"status":{"messages":100}}'; do
    new_case "unreadable-$side-${#garbage}"
    echo "$garbage" > "$HOME/$side"
    run
    expect 3 1
    [[ "$err" == *"warning: couldn't read the counts from slacrawl doctor $side the sync"* ]] || bad "expected the unreadable warning, got: $err"
    [[ ! -e "$stamp" ]] || bad "a warned run must not be remembered"
  done
done

new_case more-messages
doctor_says after 7 7 0 150
run
expect 0 1

[[ $fail -eq 0 ]] && echo "ok: slacrawl-sync"
exit $fail
