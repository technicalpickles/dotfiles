#!/usr/bin/env bash
# Checks which copy of each mise tool the calling shell finds. Run it as a plain
# Bash tool command: it inherits that shell's PATH, which is the thing under test.
# `mise ls` can't answer this, it only says what is installed.
#
# Prints PASS or FAIL, one line per tool that resolves somewhere else.
set -uo pipefail

shims="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims"
checked=0
fail=0

for shim in "$shims"/*; do
  [ -x "$shim" ] || continue
  tool="$(basename "$shim")"
  found="$(command -v "$tool" || true)"
  checked=$((checked + 1))
  case "$found" in
    "$shims/$tool" | "$HOME/.pickles/bin/$tool") ;;
    *)
      echo "FAIL: $tool is ${found:-not found}, expected mise's"
      fail=1
      ;;
  esac
done

if [ "$checked" -eq 0 ]; then
  echo "FAIL: no mise shims in $shims"
  exit 1
fi
[ "$fail" -eq 0 ] && echo "PASS: all $checked mise tools resolve to mise"
exit "$fail"
