#!/usr/bin/env bash
# scripts/test runs what matches scripts/test-*, so a test anywhere else never runs in CI or on
# pre-push. bin/test-read-json sat in bin/ for months that way. This fails on any executable,
# tracked file named like a test outside scripts/, and on a `# test: manual` skip with no reason.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
fail=0

while read -r mode _ _ path; do
  [ "$mode" = 100755 ] || continue
  case "$path" in scripts/*) continue ;; esac
  name="${path##*/}"
  name="${name%.*}"
  case "$name" in
    test-* | test_* | *-test | *_test)
      echo "FAIL: $path looks like a test, but scripts/test only runs scripts/test-*. Move it to scripts/test-<name>."
      fail=1
      ;;
  esac
done < <(git ls-files -s)

for t in scripts/test-*; do
  if grep -q '^# test: manual' "$t" && ! grep -qE '^# test: manual \(.+\)' "$t"; then
    echo "FAIL: $t skips itself with '# test: manual' but gives no reason. Write '# test: manual (why it can't run unattended)'."
    fail=1
  fi
done

[ "$fail" -eq 0 ] && echo "ok: every test is under scripts/test-*, and every manual skip says why"
exit "$fail"
