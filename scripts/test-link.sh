#!/usr/bin/env bash
# Tests the safe link() function. scripts/test runs it with --yes; without it, it prompts.
#
# Usage:
#   ./scripts/test-link.sh          # interactive tests
#   ./scripts/test-link.sh --yes    # auto-yes tests

set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DIR

for arg in "$@"; do
  case "$arg" in
    --yes | -y) export DOTPICKLES_YES=1 ;;
  esac
done

source "$DIR/functions.sh"

fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}
# A "no" answer is fine when run by hand; with --yes nothing should have been declined.
declined() {
  if [ -n "${DOTPICKLES_YES:-}" ]; then
    bad "$1"
  else
    echo "INFO: $1 (expected if you answered 'n')"
  fi
}

TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT

echo "=== Test directory: $TEST_DIR ==="
echo

# Test 1: target doesn't exist -> creates symlink
echo "--- Test 1: target doesn't exist ---"
mkdir -p "$TEST_DIR/source/thing"
echo "hello" > "$TEST_DIR/source/thing/file.txt"
link "source/thing" "$TEST_DIR/result1"
if [ -L "$TEST_DIR/result1" ]; then
  echo "PASS: symlink created"
else
  bad "expected symlink at $TEST_DIR/result1"
fi
echo

# Test 2: correct symlink -> no-op
echo "--- Test 2: correct symlink (no-op) ---"
link "source/thing" "$TEST_DIR/result1"
echo "PASS: no error on re-link"
echo

# Test 3: wrong symlink -> prompt/auto-replace
echo "--- Test 3: wrong symlink ---"
ln -s "/nonexistent/old/path" "$TEST_DIR/result3"
link "source/thing" "$TEST_DIR/result3"
if [ -L "$TEST_DIR/result3" ] && [ "$(readlink "$TEST_DIR/result3")" = "$DIR/source/thing" ]; then
  echo "PASS: symlink repointed"
else
  declined "symlink not repointed"
fi
echo

# Test 3b: wrong symlink to a real directory -> repointed, nothing created inside that directory
echo "--- Test 3b: wrong symlink to a directory ---"
mkdir -p "$TEST_DIR/olddir"
ln -s "$TEST_DIR/olddir" "$TEST_DIR/result3b"
link "source/thing" "$TEST_DIR/result3b"
if [ "$(readlink "$TEST_DIR/result3b")" = "$DIR/source/thing" ] && [ -z "$(ls -A "$TEST_DIR/olddir")" ]; then
  echo "PASS: symlink to a directory repointed"
else
  bad "symlink to a directory not repointed, or a link was made inside it: $(readlink "$TEST_DIR/result3b"), olddir has: $(ls -A "$TEST_DIR/olddir")"
fi
echo

# Test 4: real directory -> prompt/auto-backup-and-replace
echo "--- Test 4: real directory exists ---"
mkdir -p "$TEST_DIR/result4"
echo "precious data" > "$TEST_DIR/result4/config.json"
link "source/thing" "$TEST_DIR/result4"
if [ -L "$TEST_DIR/result4" ]; then
  echo "PASS: directory replaced with symlink"
  backup=$(ls -d "$TEST_DIR"/result4.backup.* 2> /dev/null | head -1)
  if [ -n "$backup" ] && [ -f "$backup/config.json" ]; then
    echo "PASS: backup exists with original content"
  else
    bad "backup missing or incomplete"
  fi
else
  declined "directory not replaced"
fi
echo

# Test 5: real file -> prompt/auto-backup-and-replace
echo "--- Test 5: real file exists ---"
echo "important stuff" > "$TEST_DIR/result5"
link "source/thing" "$TEST_DIR/result5"
if [ -L "$TEST_DIR/result5" ]; then
  echo "PASS: file replaced with symlink"
  backup=$(ls "$TEST_DIR"/result5.backup.* 2> /dev/null | head -1)
  if [ -n "$backup" ]; then
    echo "PASS: backup exists"
  else
    bad "backup missing"
  fi
else
  declined "file not replaced"
fi
echo

# Test 6: no nested symlinks
echo "--- Test 6: no nested symlinks ---"
mkdir -p "$TEST_DIR/result6"
DOTPICKLES_YES=1 link "source/thing" "$TEST_DIR/result6"
if [ -L "$TEST_DIR/result6" ] && [ ! -e "$TEST_DIR/result6/thing" ]; then
  echo "PASS: no nested symlink"
else
  bad "nested symlink detected or replacement failed"
fi
echo

echo "=== Done ==="
exit $fail
