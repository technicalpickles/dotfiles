#!/usr/bin/env bash
# skills.sh must visit every source in the lock and name only the locked skills. A stub npx that
# reads stdin like the real one stands in for it: without </dev/null the first add eats the pipe
# and later sources never install.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/home"
# Like the real one, it installs each skill named with -s under $HOME/.agents/skills.
install='while [ $# -gt 0 ]; do [ "$1" = -s ] && mkdir -p "$HOME/.agents/skills/$2"; shift; done'
printf '#!/bin/sh\ncat > /dev/null\necho "$@" >> "%s/calls"\n%s\n' "$tmp" "$install" > "$tmp/bin/npx"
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
printf '#!/bin/sh\ncat > /dev/null\necho "$@" >> "%s/fail-calls"\necho "$*" | grep -qF -f "%s/fail-list" && exit 1\n%s\n' "$tmp" "$tmp" "$install" > "$tmp/bin/npx"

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

# A source can exit 0 while skipping a skill that no longer exists upstream. The missing skill
# must be named and the exit non-zero, without blaming the source or the skills that installed.
mkdir -p "$tmp/gone-repo/agents" "$tmp/gone-home"
cp skills.sh functions.sh "$tmp/gone-repo/"
cat > "$tmp/gone-repo/agents/.skill-lock.json" << 'JSON'
{"skills": {
  "kept": {"source": "a/pair", "sourceType": "github"},
  "gone": {"source": "a/pair", "sourceType": "github"}
}}
JSON
printf '#!/bin/sh\ncat > /dev/null\nwhile [ $# -gt 0 ]; do [ "$1" = -s ] && [ "$2" != gone ] && mkdir -p "$HOME/.agents/skills/$2"; shift; done\nexit 0\n' > "$tmp/bin/npx"

status=0
(cd "$tmp/gone-repo" && HOME="$tmp/gone-home" PATH="$tmp/bin:$PATH" DOTPICKLES_ROLE=claude-code-remote ./skills.sh) > "$tmp/gone-out" 2>&1 || status=$?

[ "$status" != 0 ] || {
  cat "$tmp/gone-out"
  echo "FAIL: skills.sh exited 0 with a skill missing"
  exit 1
}
grep -qx "    gone" "$tmp/gone-out" || {
  cat "$tmp/gone-out"
  echo "FAIL: missing skill not named"
  exit 1
}
! grep -qE "^    (kept|a/pair)" "$tmp/gone-out" || {
  cat "$tmp/gone-out"
  echo "FAIL: installed skill or its source named as a problem"
  exit 1
}
echo "ok: skill missing upstream named, exit $status"
