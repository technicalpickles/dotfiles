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
  cat > "$shims/slacrawl" << 'SH'
#!/usr/bin/env bash
case "$*" in
  --version) echo "slacrawl fake" ;;
  "--json doctor")
    cat "$HOME/doctor.json"
    ;;
  "--no-color sync --source wiretap")
    echo sync >> "$HOME/syncs"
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
  doctor_says 7 7 0 100
}

# doctor_says <candidates> <decoded> <failures> <messages>
doctor_says() {
  printf '{"desktop_source":{"indexeddb":{"candidate_count":%s,"decoded_blob_count":%s,"decode_failure_count":%s}},"status":{"messages":%s}}\n' \
    "$1" "$2" "$3" "$4" > "$HOME/doctor.json"
}

run() {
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
  doctor_says "$@"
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
warns no-messages "the archive has no messages" 7 7 0 0

# The drop has to keep warning, or the next scheduled run would turn the job green again.
new_case fewer-messages
run
expect 0 1
echo "changed state" > "$blob"
doctor_says 7 7 0 99
for n in 2 3; do
  run
  expect 3 "$n"
  [[ "$err" == *"warning: the archive went from 100 messages to 99"* ]] || bad "expected the shrink warning, got: $err"
done
doctor_says 7 7 0 150
run
expect 0 4

new_case forced-run-warns
run
expect 0 1
doctor_says 7 6 0 100
run --force
expect 3 2
run
expect 3 3

for garbage in 'not json' '{"status":{"messages":100}}'; do
  new_case "unreadable-${#garbage}"
  echo "$garbage" > "$HOME/doctor.json"
  run
  expect 3 1
  [[ "$err" == *"warning: couldn't read the counts from slacrawl doctor"* ]] || bad "expected the unreadable warning, got: $err"
  [[ ! -e "$stamp" ]] || bad "a warned run must not be remembered"
done

[[ $fail -eq 0 ]] && echo "ok: slacrawl-sync"
exit $fail
