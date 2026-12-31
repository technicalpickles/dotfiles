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

# The remaining tests run with a temp HOME and a prompt that answers "no".
ORIG_HOME="$HOME"
export HOME="$TEST_DIR/home"
mkdir -p "$HOME"
ORIG_YES="${DOTPICKLES_YES:-}"
ORIG_DIR="$DIR"
unset DOTPICKLES_YES

# Test 7: link into .claude/worktrees/ whose target exists -> repointed without asking
echo "--- Test 7: link into a worktree is repointed ---"
mkdir -p "$TEST_DIR/wt/.claude/worktrees/x/source/thing"
ln -s "$TEST_DIR/wt/.claude/worktrees/x/source/thing" "$HOME/result7"
link "source/thing" "$HOME/result7" < /dev/null > /dev/null
if [ "$(readlink "$HOME/result7")" = "$DIR/source/thing" ]; then
  echo "PASS: worktree link repointed"
else
  bad "worktree link not repointed: $(readlink "$HOME/result7")"
fi
echo

# Test 7b: same for .git/wt/
echo "--- Test 7b: link into .git/wt/ is repointed ---"
mkdir -p "$TEST_DIR/repo/.git/wt/y/source/thing"
ln -s "$TEST_DIR/repo/.git/wt/y/source/thing" "$HOME/result7b"
link "source/thing" "$HOME/result7b" < /dev/null > /dev/null
if [ "$(readlink "$HOME/result7b")" = "$DIR/source/thing" ]; then
  echo "PASS: .git/wt link repointed"
else
  bad ".git/wt link not repointed: $(readlink "$HOME/result7b")"
fi
echo

# Test 7c: when the current source is itself in a worktree, fall back to asking
echo "--- Test 7c: source in a worktree is not auto-repointed ---"
DIR="$TEST_DIR/wt2/.claude/worktrees/z"
mkdir -p "$DIR/source/thing"
ln -s "$TEST_DIR/wt/.claude/worktrees/x/source/thing" "$HOME/result7c"
link "source/thing" "$HOME/result7c" < /dev/null > /dev/null
DIR="$ORIG_DIR"
if [ "$(readlink "$HOME/result7c")" = "$TEST_DIR/wt/.claude/worktrees/x/source/thing" ]; then
  echo "PASS: asked (and was declined) instead of repointing"
else
  bad "link was repointed to a worktree source without asking"
fi
report_skipped_links > /dev/null # clear what Test 7c skipped
echo

# Test 8: a hand-made link elsewhere still asks (the answer comes from stdin), and a "no" leaves it alone
echo "--- Test 8: hand-made link still asks ---"
mkdir -p "$TEST_DIR/elsewhere"
ln -s "$TEST_DIR/elsewhere" "$HOME/result8"
out8="$(link "source/thing" "$HOME/result8" <<< "n")"
if [ "$(readlink "$HOME/result8")" = "$TEST_DIR/elsewhere" ] && [[ "$out8" == *"skipped (wrong symlink)"* ]]; then
  echo "PASS: asked, and left alone on 'n'"
else
  bad "hand-made link was changed or not skipped: $out8"
fi
echo

# Test 9: a skipped mismatch is printed again by report_skipped_links
echo "--- Test 9: skipped mismatch is reported again ---"
ln -s "$TEST_DIR/elsewhere" "$HOME/result9"
link "source/thing" "$HOME/result9" <<< "n" > /dev/null # runs in this shell, so it records
summary="$(report_skipped_links)"
if [[ "$summary" == *"result9"* ]] && [[ "$summary" == *"$TEST_DIR/elsewhere"* ]]; then
  echo "PASS: skipped link in the summary"
else
  bad "skipped link missing from summary: $summary"
fi
echo

# Test 9b: a script's EXIT trap prints it at the end of the run
echo "--- Test 9b: summary at the end of a run ---"
final="$(
  DIR="$ORIG_DIR" HOME="$HOME" bash -c '
    source "$DIR/functions.sh"
    ln -s "$HOME/../elsewhere" "$HOME/result9b"
    link source/thing "$HOME/result9b" <<< n
    echo "end of script"
  '
)"
last="$(printf '%s\n' "$final" | tail -2)"
if [[ "$last" == *"result9b"* ]] && [[ "$final" == *"end of script"* ]]; then
  echo "PASS: summary printed after the script's last output"
else
  bad "no summary after the script ended: $final"
fi
echo

# Test 10: a parent's summary names links skipped by a child script, and nothing is printed mid-run
echo "--- Test 10: child script skips appear in the parent's final summary ---"
mkdir -p "$TEST_DIR/t10"
ln -s "$TEST_DIR/elsewhere" "$HOME/parent10"
ln -s "$TEST_DIR/elsewhere" "$HOME/child10"
cat > "$TEST_DIR/t10/child.sh" << 'CHILD'
#!/usr/bin/env bash
source "$DIR/functions.sh"
link source/thing "$HOME/child10" <<< n
echo "child done"
[ -z "$CHILD_FAILS" ] || exit 3
CHILD
chmod +x "$TEST_DIR/t10/child.sh"
cat > "$TEST_DIR/t10/parent.sh" << 'PARENT'
#!/usr/bin/env bash
set -eo pipefail
source "$DIR/functions.sh"
start_skipped_links_summary
link source/thing "$HOME/parent10" <<< n
"$T10/child.sh"
echo "parent done"
PARENT
chmod +x "$TEST_DIR/t10/parent.sh"
for mode in ok fails; do
  out10="$(DIR="$ORIG_DIR" T10="$TEST_DIR/t10" CHILD_FAILS="$([ $mode = fails ] && echo 1)" "$TEST_DIR/t10/parent.sh" 2>&1 || true)"
  tail10="$(printf '%s\n' "$out10" | tail -4)"
  before="${out10%%wrong symlink(s) were skipped*}"
  if [[ "$tail10" == *"2 wrong symlink(s)"* ]] && [[ "$tail10" == *"parent10"* ]] && [[ "$tail10" == *"child10"* ]] && [[ "$(printf '%s' "$out10" | grep -c 'wrong symlink(s) were skipped')" = 1 ]] && [[ "$before" == *"child done"* ]]; then
    echo "PASS ($mode): one summary at the end naming both links"
  else
    bad "summary missing or misplaced ($mode): $out10"
  fi
done
echo

export HOME="$ORIG_HOME"
[ -n "$ORIG_YES" ] && export DOTPICKLES_YES="$ORIG_YES"

echo "=== Done ==="
exit $fail
