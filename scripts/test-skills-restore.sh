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

# A source that fails must not stop the rest, in either loop: every source is still tried, the
# failures are named, and the exit is non-zero. Runs a copy of skills.sh against a fixture lock,
# since the real lock has no git sources.
repo="$tmp/repo"
mkdir -p "$repo/agents" "$tmp/fail-home"
cp skills.sh functions.sh "$repo/"
cat > "$repo/agents/.skill-lock.json" << 'JSON'
{"skills": {
  "one": {"source": "a/one", "sourceType": "github"},
  "two": {"source": "b/two", "sourceType": "github"},
  "three": {"sourceType": "git", "sourceUrl": "https://git.example/c/three.git"},
  "four": {"sourceType": "git", "sourceUrl": "https://git.example/d/four.git"}
}}
JSON
printf 'add a/one \nadd https://git.example/c/three.git \n' > "$tmp/fail-list"
printf '#!/bin/sh\ncat > /dev/null\necho "$@" >> "%s/fail-calls"\necho "$*" | grep -qF -f "%s/fail-list" && exit 1\nexit 0\n' "$tmp" "$tmp" > "$tmp/bin/npx"

status=0
(cd "$repo" && HOME="$tmp/fail-home" PATH="$tmp/bin:$PATH" DOTPICKLES_ROLE=claude-code-remote ./skills.sh) > "$tmp/fail-out" 2>&1 || status=$?

[ "$status" != 0 ] || {
  cat "$tmp/fail-out"
  echo "FAIL: skills.sh exited 0 with failing sources"
  exit 1
}
for src in a/one b/two https://git.example/c/three.git https://git.example/d/four.git; do
  grep -qF "add $src " "$tmp/fail-calls" || {
    cat "$tmp/fail-out"
    echo "FAIL: $src never tried after an earlier failure"
    exit 1
  }
done
for src in a/one https://git.example/c/three.git; do
  grep -qF "    $src" "$tmp/fail-out" || {
    cat "$tmp/fail-out"
    echo "FAIL: failed source $src not named"
    exit 1
  }
done
for src in b/two https://git.example/d/four.git; do
  ! grep -qF "    $src" "$tmp/fail-out" || {
    echo "FAIL: $src named as failed but it installed"
    exit 1
  }
done
echo "ok: failing sources named, the rest still tried, exit $status"
