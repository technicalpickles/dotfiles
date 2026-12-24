#!/usr/bin/env bash
# bin/local-bin must run the lockfile's tools even when node_modules is missing and a different
# tsc is on PATH. A fake global tsc stands in for the cloud image's TypeScript 6.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cp -R "$root/bin" "$root/package.json" "$root/package-lock.json" "$root/tsconfig.json" "$tmp/"
mkdir -p "$tmp/home" "$tmp/fakebin"
cp "$root"/home/.finicky.ts "$root"/home/finicky.d.ts "$tmp/home/"
printf '#!/bin/sh\necho "FAIL: global tsc ran" >&2\nexit 99\n' > "$tmp/fakebin/tsc"
chmod +x "$tmp/fakebin/tsc"

cd "$tmp"
PATH="$tmp/fakebin:$PATH" npm run typecheck > "$tmp/out" 2>&1 || {
  cat "$tmp/out"
  echo "FAIL: typecheck did not pass from a clean checkout"
  exit 1
}
grep -q "running npm ci" "$tmp/out" || {
  cat "$tmp/out"
  echo "FAIL: node_modules was not installed first"
  exit 1
}
want="$(node -p "require('./package-lock.json').packages['node_modules/typescript'].version")"
got="$(node_modules/.bin/tsc -v | awk '{print $2}')"
[ "$got" = "$want" ] || {
  echo "FAIL: tsc $got, lockfile pins $want"
  exit 1
}
echo "ok: typecheck ran tsc $got after installing it"
