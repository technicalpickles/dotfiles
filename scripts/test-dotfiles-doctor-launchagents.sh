#!/usr/bin/env bash
# Tests dotfiles-doctor's LaunchAgent checks against the real launchd, using
# throwaway jobs (com.technicalpickles.doctor-test-<pid>-*) that are always
# booted out again. Each broken case has a healthy twin.
#
# Every case is its own dotfiles tree and HOME, so the doctor's exit status
# belongs to that one job. sysctl is faked so the result doesn't depend on when
# this machine last woke.
#
# Skips itself off macOS and where there is no gui launchd domain (CI).
set -uo pipefail

if [[ "$(uname)" != Darwin ]]; then
  echo "skip: not macOS"
  exit 0
fi
if ! launchctl print "gui/$UID" > /dev/null 2>&1; then
  echo "skip: no gui/$UID launchd domain to load jobs into"
  exit 0
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
prefix="com.technicalpickles.doctor-test-$$"
loaded=()

cleanup() {
  local label
  for label in ${loaded[@]+"${loaded[@]}"}; do
    launchctl bootout "gui/$UID/$label" 2> /dev/null
  done
  rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

# What the fake sysctl reports as the last wake and boot: long ago unless a case changes it.
mkdir -p "$tmp/fakebin"
printf '#!/bin/sh\necho "{ sec = $(cat "%s/$2"), usec = 0 } fake"\n' "$tmp" > "$tmp/fakebin/sysctl"
chmod +x "$tmp/fakebin/sysctl"
echo 1000 > "$tmp/kern.waketime"
echo 1000 > "$tmp/kern.boottime"

# make_case <case> <plist body> [subdir]: a tree with one job, linked into its HOME.
make_case() {
  local name="$1" body="$2" subdir="${3:-}"
  local dir="$tmp/$name" label="$prefix-$1"
  local plist="$dir/repo/LaunchAgents/${subdir:+$subdir/}$label.plist"

  mkdir -p "$dir/repo/bin" "$(dirname "$plist")" "$dir/home/Library/LaunchAgents" "$dir/home/.local/state/launchagents"
  cp "$root/bin/dotfiles-doctor" "$dir/repo/bin/"
  cp "$root/functions.sh" "$dir/repo/"
  cat > "$plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- launchd accepts -- in a comment, and the real plists have it -->
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>StandardErrorPath</key><string>$dir/job.err</string>
$body
</dict></plist>
PLIST
  ln -s "$plist" "$dir/home/Library/LaunchAgents/$label.plist"
}

args() {
  echo "<key>ProgramArguments</key><array><string>/bin/bash</string><string>-c</string><string>$1</string></array>"
}
at_load='<key>RunAtLoad</key><true/>'
keepalive='<key>RunAtLoad</key><true/><key>KeepAlive</key><true/>'
daily='<key>StartInterval</key><integer>86400</integer>'
calendar() {
  echo "<key>StartCalendarInterval</key>$1"
}

load() {
  local name
  for name in "$@"; do
    local plist
    plist=$(readlink "$tmp/$name/home/Library/LaunchAgents/$prefix-$name.plist")
    if launchctl bootstrap "gui/$UID" "$plist"; then
      loaded+=("$prefix-$name")
    else
      bad "couldn't bootstrap $name"
    fi
  done
}

# Wait for a RunAtLoad job's run to have ended.
ran() {
  local i out
  for ((i = 0; i < 100; i++)); do
    out=$(launchctl print "gui/$UID/$prefix-$1" 2> /dev/null)
    grep -qE $'^\tlast (exit code = [0-9]|terminating signal = )' <<< "$out" && return 0
    sleep 0.1
  done
  bad "$1 never finished a run"
}

# doctor <case> <expected exit> <expected line for the job> [role]
doctor() {
  local name="$1" want_rc="$2" want="$3" role="${4:-home}"
  local dir="$tmp/$name" out rc line
  out=$(HOME="$dir/home" DOTPICKLES_ROLE="$role" PATH="$tmp/fakebin:$PATH" \
    MISE_DATA_DIR="$real_mise_data" MISE_CONFIG_DIR="$tmp/mise-config" \
    "$dir/repo/bin/dotfiles-doctor" 2>&1)
  rc=$?
  out=$(sed $'s/\033\\[[0-9;]*m//g' <<< "$out")
  echo "--- $name (role $role, exit $rc)"
  grep -A1 -F "$prefix-$name" <<< "$out" | grep -v 'Library/LaunchAgents\|^--$\|git available'
  [[ $rc -eq $want_rc ]] || bad "$name: expected exit $want_rc, got $rc: $out"
  if [[ -n "$want" ]]; then
    line="$prefix-$name -> $want"
    grep -qF "$line" <<< "$out" || bad "$name: expected '$line'"
  elif grep -qF "$prefix-$name" <<< "$out"; then
    bad "$name: role $role should not check this job"
  fi
}

# The doctor's tool checks run against the fake HOME; keep mise's shim quiet there.
real_mise_data="${MISE_DATA_DIR:-$HOME/.local/share/mise}"
mkdir -p "$tmp/mise-config"

# --- not loaded ---
make_case not-loaded "$(args 'exit 0')$at_load"
make_case is-loaded "$(args 'exit 0')$at_load"
# --- last exit code ---
make_case exit-1 "$(args 'exit 1')$at_load"
make_case exit-0 "$(args 'exit 0')$at_load"
# --- killed by a signal (launchd then reports no exit code at all) ---
make_case killed "$(args 'kill -9 $$')$at_load"
make_case not-killed "$(args 'true')$at_load"
# --- KeepAlive ---
make_case keepalive-down "$(args 'exit 0')$keepalive"
make_case keepalive-up "$(args 'exec sleep 300')$keepalive"
# --- staleness ---
for name in stale fresh never-succeeded newly-linked just-woke just-booted; do
  make_case "$name" "$(args 'exit 0')$daily"
done
# --- schedules ---
make_case day-key "$(args 'exit 0')$(calendar '<dict><key>Day</key><integer>1</integer></dict>')"
make_case hour-keys "$(args 'exit 0')$(calendar '<array><dict><key>Hour</key><integer>12</integer><key>Minute</key><integer>0</integer></dict><dict><key>Hour</key><integer>21</integer><key>Minute</key><integer>0</integer></dict></array>')"
make_case quarter-hourly "$(args 'exit 0')$(calendar '<array><dict><key>Minute</key><integer>0</integer></dict><dict><key>Minute</key><integer>15</integer></dict><dict><key>Minute</key><integer>30</integer></dict><dict><key>Minute</key><integer>45</integer></dict></array>')"
make_case weekly "$(args 'exit 0')$(calendar '<dict><key>Weekday</key><integer>7</integer><key>Hour</key><integer>3</integer><key>Minute</key><integer>0</integer></dict>')"
# --- role gate ---
make_case home-job "$(args 'exit 0')$at_load" home

load is-loaded exit-1 exit-0 killed not-killed keepalive-down keepalive-up \
  stale fresh never-succeeded newly-linked just-woke just-booted day-key hour-keys quarter-hourly weekly
for name in is-loaded exit-1 exit-0 killed not-killed; do ran "$name"; done
ran keepalive-down

stamp() {
  echo "$tmp/$1/home/.local/state/launchagents/$prefix-$1"
}
for name in stale just-woke just-booted; do touch -t "$(/bin/date -v-3d +%Y%m%d%H%M)" "$(stamp "$name")"; done
touch "$(stamp fresh)"
touch -h -t "$(/bin/date -v-3d +%Y%m%d%H%M)" "$tmp/never-succeeded/home/Library/LaunchAgents/$prefix-never-succeeded.plist"

doctor not-loaded 1 "not loaded"
doctor is-loaded 0 "loaded, no failed run"
doctor exit-1 1 "last run exited 1"
doctor exit-0 0 "loaded, no failed run"
doctor killed 1 "last run was killed by a signal (Killed: 9)"
doctor not-killed 0 "loaded, no failed run"
doctor keepalive-down 1 "KeepAlive job is not running"
doctor keepalive-up 0 "loaded, running (KeepAlive)"
doctor stale 1 "stale: last success 3d ago (max gap 1d)"
doctor fresh 0 "loaded, last success"
doctor never-succeeded 1 "no recorded success (reload it?)"
doctor newly-linked 0 "loaded, no success recorded yet (max gap 1d)"
date +%s > "$tmp/kern.waketime"
doctor just-woke 0 "loaded, last success 3d ago (max gap 1d)"
echo 1000 > "$tmp/kern.waketime"
# Two hours up: past the wake grace, but a daily job hasn't had its slot yet.
echo $(($(date +%s) - 7200)) > "$tmp/kern.boottime"
doctor just-booted 0 "loaded, last success 3d ago (max gap 1d)"
echo 1000 > "$tmp/kern.boottime"
doctor day-key 1 "can't judge this job: unsupported StartCalendarInterval key: Day"
doctor hour-keys 0 "loaded, no success recorded yet (max gap 15h)"
doctor quarter-hourly 0 "loaded, no success recorded yet (max gap 15m)"
doctor weekly 0 "loaded, no success recorded yet (max gap 7d)"
doctor home-job 1 "not loaded" home
doctor home-job 0 "" work

# Run through a symlinked repo, the way ~/.pickles/bin is: links still match.
ln -s "$tmp/exit-0/repo" "$tmp/pickles"
out=$(HOME="$tmp/exit-0/home" DOTPICKLES_ROLE=home PATH="$tmp/fakebin:$PATH" \
  MISE_DATA_DIR="$real_mise_data" MISE_CONFIG_DIR="$tmp/mise-config" "$tmp/pickles/bin/dotfiles-doctor" 2>&1)
rc=$?
echo "--- exit-0 via a symlinked repo (exit $rc)"
grep -F "$prefix-exit-0.plist" <<< "$out"
[[ $rc -eq 0 ]] || bad "through a symlinked repo the doctor exits $rc: $out"

[[ $fail -eq 0 ]] && echo "ok: dotfiles-doctor LaunchAgent checks"
exit $fail
