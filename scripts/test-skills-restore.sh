#!/usr/bin/env bash
# skills.sh must visit every source in the lock and name only the locked skills. A stub npx that
# reads stdin like the real one stands in for it: without </dev/null the first add eats the pipe
# and later sources never install.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/home"
printf '#!/bin/sh\ncat > /dev/null\necho "$@" >> "%s/calls"\n' "$tmp" > "$tmp/bin/npx"
chmod +x "$tmp/bin/npx"

cd "$root"
HOME="$tmp/home" PATH="$tmp/bin:$PATH" DOTPICKLES_ROLE=claude-code-remote ./skills.sh > "$tmp/out" 2>&1 \
  || {
    cat "$tmp/out"
    echo "FAIL: skills.sh exited non-zero"
    exit 1
  }

want="$(jq -r '[.skills[] | select(.sourceType == "github") | .source] | unique | length' agents/.skill-lock.json)"
got="$(wc -l < "$tmp/calls")"
[ "$got" = "$want" ] || {
  cat "$tmp/calls"
  echo "FAIL: $got sources installed, lock has $want"
  exit 1
}

while read -r source n; do
  grep -q "add $source " "$tmp/calls" || {
    echo "FAIL: $source never installed"
    exit 1
  }
  flags="$(grep "add $source " "$tmp/calls" | grep -o ' -s ' | wc -l)"
  [ "$flags" = "$n" ] || {
    echo "FAIL: $source got $flags -s flags, lock names $n"
    exit 1
  }
done < <(jq -r '[.skills | to_entries[] | select(.value.sourceType == "github")] | group_by(.value.source)[] | "\(.[0].value.source) \(length)"' agents/.skill-lock.json)
echo "ok: $got sources restored, each with only its locked skills"
