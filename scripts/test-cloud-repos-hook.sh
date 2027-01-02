#!/usr/bin/env bash
# Tests bin/claude-cloud-repos-hook. On 2027-01-02 a session on an environment
# that listed a repository started without it, and nothing said so.
set -uo pipefail
hook="$(cd "$(dirname "$0")/.." && pwd)/bin/claude-cloud-repos-hook"
fail=0

check() { # check DESCRIPTION EXPECTED_SUBSTRING|"" REPOS
  local out
  out=$(DOTPICKLES_SESSION_REPOS="$3" "$hook")
  if { [ -z "$2" ] && [ -z "$out" ]; } || { [ -n "$2" ] && [[ $out == *"$2"* ]]; }; then
    echo "ok   $1"
  else
    echo "FAIL $1 -> $out"
    fail=1
  fi
}

check "no list, no message" "" ""
check "only spaces, no message" "" "   "
check "names every repo" "acme/app acme/plugins" "acme/app  acme/plugins"
check "asks for push" 'add_repo with access "push"' "acme/app"

exit "$fail"
