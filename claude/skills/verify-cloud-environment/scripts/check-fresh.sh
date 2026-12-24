#!/usr/bin/env bash
# Run inside a child cloud session. Says whether this microVM's setup ran for this session or
# was reused from an older build. Setup results are cached (ADR 0077), so a green check run on a
# reused build proves nothing about the code under test.
#
# A fresh build installs its tools after the VM boots; a reused one carries installs that predate
# boot. Compares the newest mise install's birth time with the boot time.
#
# Usage: check-fresh.sh [--boot EPOCH] [--born EPOCH]   (flags exist for the test; default reads the machine)
# Exit: 0 PASS, 1 FAIL (stale build), 2 UNSURE (no install, or no birth time on this filesystem).
set -euo pipefail

boot="" born=""
while [ $# -gt 0 ]; do
  case "$1" in
    --boot) boot="$2" ;;
    --born) born="$2" ;;
    *)
      echo "UNSURE: unknown argument $1"
      exit 2
      ;;
  esac
  shift 2
done

if [ -z "$boot" ]; then boot="$(date -d "$(uptime -s)" +%s)"; fi
if [ -z "$born" ]; then
  born=0
  for dir in "${MISE_DATA_DIR:-$HOME/.local/share/mise}"/installs/*/*; do
    [ -e "$dir" ] || continue
    t="$(stat -c %W "$dir")"
    [ "$t" -gt "$born" ] && born="$t"
  done
fi

if [ "$born" -le 0 ]; then
  echo "UNSURE: no mise install with a birth time, so build age is unknown"
  exit 2
fi
if [ "$born" -lt "$boot" ]; then
  echo "FAIL: newest tool install ($(date -u -d "@$born" +%FT%TZ)) predates boot ($(date -u -d "@$boot" +%FT%TZ)). Reused build: bust the cache (change the setup script's first line) and rerun."
  exit 1
fi
echo "PASS: newest tool install ($(date -u -d "@$born" +%FT%TZ)) is after boot ($(date -u -d "@$boot" +%FT%TZ))"
