#!/usr/bin/env bash
# bin/adr replaces adr-tools, which crashes on `list` and renames files before crashing on `update`.
# Those two must be refused without touching doc/adr; `new` must number the next ADR, add one
# line to the README index in this repo's format, and write the doc/adr/CLAUDE.md template.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cp -R "$root/bin" "$tmp/"
mkdir -p "$tmp/doc"
cp -R "$root/doc/adr" "$tmp/doc/adr"
ln -s doc "$tmp/docs"
cd "$tmp"

before="$(cd doc/adr && cksum ./*.md)"
for cmd in list update; do
  if bin/adr "$cmd" > "$tmp/out" 2>&1; then
    cat "$tmp/out"
    echo "FAIL: bin/adr $cmd should be refused"
    exit 1
  fi
  grep -q "not supported" "$tmp/out" || {
    cat "$tmp/out"
    echo "FAIL: bin/adr $cmd gave no clear message"
    exit 1
  }
done
[ "$(cd doc/adr && cksum ./*.md)" = "$before" ] || {
  echo "FAIL: refused commands changed doc/adr"
  exit 1
}

cp doc/adr/README.md "$tmp/readme.before"
last="$(cd doc/adr && ls [0-9]*.md | tail -1 | cut -c1-4)"
num=$((10#$last + 1))
want="$(printf '%04d' "$num")"
bin/adr new "Probe thing" > "$tmp/out" 2>&1 || {
  cat "$tmp/out"
  echo "FAIL: bin/adr new failed"
  exit 1
}
[ -f "doc/adr/$want-probe-thing.md" ] || {
  cat "$tmp/out"
  ls doc/adr | tail -3
  echo "FAIL: expected doc/adr/$want-probe-thing.md"
  exit 1
}

# The index gains exactly one line, in this repo's form, and the rest is byte for byte as it was.
{
  cat "$tmp/readme.before"
  echo "- [$num. probe-thing]($want-probe-thing.md)"
} > "$tmp/readme.want"
cmp -s "$tmp/readme.want" doc/adr/README.md || {
  diff "$tmp/readme.before" doc/adr/README.md || true
  echo "FAIL: README index should differ by exactly one added '- [N. slug](file)' line, newline kept"
  exit 1
}

# The new file follows doc/adr/CLAUDE.md.
new="doc/adr/$want-probe-thing.md"
[ "$(head -1 "$new")" = "# $num. Probe thing" ] || {
  echo "FAIL: $new should start with '# $num. Probe thing'"
  exit 1
}
grep -q "^Date: $(date +%Y-%m-%d)$" "$new" || {
  echo "FAIL: $new has no Date line for today"
  exit 1
}
for heading in "## Status" "## Context" "## Decision" "## Consequences" "### Positive" "### Negative"; do
  grep -qx "$heading" "$new" || {
    echo "FAIL: $new has no '$heading' section"
    exit 1
  }
done
echo "ok: list and update refused, new made $want with one index line and the CLAUDE.md format"
