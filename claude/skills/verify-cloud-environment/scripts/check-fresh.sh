#!/usr/bin/env bash
# Run inside a child cloud session. Says whether this microVM's setup ran for this session or
# was reused from an older build. Setup results are cached (ADR 0077), so a green check run on a
# reused build proves nothing about the code under test.
#
# Reads the platform's own record. File and install times can't answer this: a mise shim installs
# a missing tool on first use, which makes an old build look new.
#
# Usage: check-fresh.sh [LOG]   (LOG exists for the test; default is the platform's log)
# Exit: 0 PASS, 1 FAIL (reused build), 2 UNSURE (no log, or it doesn't say).
set -euo pipefail

log="${1:-/tmp/env-manager.log}"

if [ ! -r "$log" ]; then
  echo "UNSURE: can't read $log"
  exit 2
fi
if grep -q '"session_mode":"resume' "$log"; then
  echo "FAIL: reused build, the setup script was skipped. Stop here: no other check means anything. Bust the cache (change the setup script's first line) and rerun."
  exit 1
fi
if grep -q '"session_mode":"new"' "$log" && grep -q 'Successfully executed init script' "$log"; then
  echo "PASS: the setup script ran for this session"
  exit 0
fi
echo "UNSURE: $log doesn't say whether the setup script ran"
exit 2
