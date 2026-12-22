#!/usr/bin/env bash
# Tests bin/launchagent-run, and that every scheduled plist runs through it
# under its own Label (dotfiles-doctor has no other way to see a success).
#
# Each plist's real shell string runs against a fake HOME with fake commands,
# so quoting mistakes show up here. The login flag is dropped: /etc/profile
# would put the real tools ahead of the fakes.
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
bin="$HOME/.pickles/bin"
stamps="$HOME/.local/state/launchagents"
mkdir -p "$bin"
cp "$root/bin/launchagent-run" "$bin/"

# Every fake records its call and exits with $tmp/status.
for name in ccusage-refresh cbm-reindex qmd slacrawl-sync task; do
  printf '#!/bin/bash\necho "%s $*" >> "%s/calls"\nexit "$(cat "%s/status")"\n' "$name" "$tmp" "$tmp" > "$bin/$name"
  chmod +x "$bin/$name"
done

# --- the wrapper itself ---
"$bin/launchagent-run" t.ok /usr/bin/true || bad "success should exit 0"
[[ -f "$stamps/t.ok" ]] || bad "success should write a stamp"
"$bin/launchagent-run" t.fail /bin/bash -c 'exit 7'
rc=$?
[[ $rc -eq 7 ]] || bad "expected the command's status 7, got $rc"
[[ ! -e "$stamps/t.fail" ]] || bad "a failed run must not write a stamp"
touch -t 202001010000 "$stamps/t.ok"
"$bin/launchagent-run" t.ok /usr/bin/false
[[ -z "$(find "$stamps/t.ok" -newer "$bin/launchagent-run")" ]] || bad "a failed run must leave the old stamp alone"

# --- every scheduled plist ---
scheduled() {
  /usr/bin/python3 - "$root" << 'PY'
import glob, plistlib, re, sys
for path in sorted(glob.glob(sys.argv[1] + "/LaunchAgents/**/*.plist", recursive=True)):
    with open(path, "rb") as f:
        # launchd accepts "--" inside an XML comment and expat doesn't.
        p = plistlib.loads(re.sub(rb"<!--.*?-->", b"", f.read(), flags=re.S))
    if "StartInterval" in p or "StartCalendarInterval" in p:
        print(p["Label"], p["ProgramArguments"][-1], sep="\t")
PY
}

list="$(scheduled)" || bad "couldn't read the plists"
count=0
while IFS=$'\t' read -r label command; do
  count=$((count + 1))
  for status in 0 1; do
    echo "$status" > "$tmp/status"
    rm -f "$stamps/$label" "$tmp/calls"
    PATH="$bin:/usr/bin:/bin" /bin/bash -c "$command" > "$tmp/out" 2>&1
    rc=$?
    [[ $rc -eq $status ]] || bad "$label: command exits $status but the job exits $rc: $(cat "$tmp/out")"
    [[ -s "$tmp/calls" ]] || bad "$label: never ran its command"
    if [[ $status -eq 0 ]]; then
      [[ -f "$stamps/$label" ]] || bad "$label: no stamp under its own Label (route it through launchagent-run $label)"
    else
      [[ ! -e "$stamps/$label" ]] || bad "$label: stamped a failed run"
    fi
  done
  if [[ "$label" == *qmd-refresh ]]; then
    echo 0 > "$tmp/status"
    rm -f "$tmp/calls"
    PATH="$bin:/usr/bin:/bin" /bin/bash -c "$command"
    [[ "$(cat "$tmp/calls")" == $'qmd update\nqmd embed' ]] || bad "$label: expected update then embed, got: $(cat "$tmp/calls")"
  fi
done <<< "$list"
[[ $count -gt 0 ]] || bad "found no scheduled plists"

[[ $fail -eq 0 ]] && echo "ok: launchagent-run, $count scheduled plists"
exit $fail
