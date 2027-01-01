#!/usr/bin/env bash
# bin/adr wraps adr-tools, which crashes on `list` and renames files before crashing on `update`.
# Those two must be refused without touching doc/adr; `new` must still number the next ADR and
# keep the README index. minimatch 3.1.4 once broke `new` and nothing noticed.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cp -R "$root/bin" "$root/package.json" "$root/package-lock.json" "$tmp/"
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

last="$(cd doc/adr && ls [0-9]*.md | tail -1 | cut -c1-4)"
want="$(printf '%04d' $((10#$last + 1)))"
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
grep -q "$want-probe-thing.md" doc/adr/README.md || {
  echo "FAIL: README index has no entry for the new ADR"
  exit 1
}
grep -q "0001-record-architecture-decisions.md" doc/adr/README.md || {
  echo "FAIL: README index lost the existing entries"
  exit 1
}
echo "ok: list and update refused, new made $want and kept the README index"
