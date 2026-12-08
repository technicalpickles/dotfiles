#!/usr/bin/env bash
# Verify gitconfig.sh's gh credential-helper decision: reset to gh when the
# system gitconfig has no helper scoped to the URL (Homebrew's bare osxkeychain
# included), leave the URL alone when it does (Coder's `helper = coder`).
# Runs in CI.
#
# Usage:
#   ./scripts/test-gh-credential-helper.sh

set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT

# shellcheck source=functions.sh
source "$DIR/functions.sh"

fail=0
check() {
  local desc=$1 want=$2 url=$3 got=keep
  system_owns_credentials_for "$url" && got=system
  if [ "$got" = "$want" ]; then
    echo "PASS: $desc"
  else
    echo "FAIL: $desc (want $want, got $got)"
    fail=1
  fi
}

system() {
  export GIT_CONFIG_SYSTEM="$TEST_DIR/system-$1"
  : > "$GIT_CONFIG_SYSTEM"
}

system empty
check "no system helper: gh takes github.com" keep https://github.com

system brew
git config --file "$GIT_CONFIG_SYSTEM" credential.helper osxkeychain
check "Homebrew osxkeychain: gh still takes github.com" keep https://github.com

system coder
git config --file "$GIT_CONFIG_SYSTEM" credential.https://github.com.helper coder
git config --file "$GIT_CONFIG_SYSTEM" credential.https://github.com.useHttpPath true
check "Coder helper: github.com left to the system" system https://github.com
check "Coder helper is github.com-only: gh takes gist" keep https://gist.github.com

system reset-only
git config --file "$GIT_CONFIG_SYSTEM" --add credential.https://github.com.helper ""
check "a bare reset isn't a helper" keep https://github.com

system unscoped
git config --file "$GIT_CONFIG_SYSTEM" credential.helper store
check "unscoped helper (store): gh still takes github.com" keep https://github.com

exit $fail
