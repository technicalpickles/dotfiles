#!/usr/bin/env bash
# The verify-cloud-environment checks must fail on the mistakes that cost rounds when we built the
# Steading environment, not just pass on a good one:
#   - a reused build (round 3 of the first validation; two stale rounds on Steading)
#   - a host a repo needs that the environment never allowed (downloads.sqlc.dev, mise-java.jdx.dev)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
skill="$root/claude/skills/verify-cloud-environment/scripts"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

expect() { # expect EXIT_CODE OUTPUT_PATTERN DESCRIPTION CMD...
  local want="$1" pat="$2" what="$3" out rc=0
  shift 3
  out="$("$@" 2>&1)" || rc=$?
  [ "$rc" = "$want" ] || bad "$what: exit $rc, wanted $want ($out)"
  grep -q -- "$pat" <<< "$out" || bad "$what: output lacks '$pat' ($out)"
}

# Freshness, with lines from real logs (2026-12-25): a fresh build passes, a reused one fails, and
# a log that doesn't say is unsure.
printf '%s\n' '{"attributes":{"session_mode":"new"},"level":"INFO","message":"Set session mode for environment"}' \
  '{"level":"INFO","message":"Successfully executed init script"}' > "$tmp/fresh.log"
echo '{"attributes":{"session_mode":"resume-cached"},"level":"INFO","message":"Set session mode for environment"}' > "$tmp/reused.log"
head -1 "$tmp/fresh.log" > "$tmp/no-setup.log"
expect 0 '^PASS' "fresh build" "$skill/check-fresh.sh" "$tmp/fresh.log"
expect 1 'reused build' "reused build" "$skill/check-fresh.sh" "$tmp/reused.log"
expect 2 '^UNSURE' "setup never ran" "$skill/check-fresh.sh" "$tmp/no-setup.log"
expect 2 '^UNSURE' "no log" "$skill/check-fresh.sh" "$tmp/missing.log"

# Allowlist drift, with the real skift hosts file and an environment missing two of its hosts.
mkdir -p "$tmp/skift/.claude/cloud"
cat > "$tmp/skift/.claude/cloud/hosts.txt" << 'HOSTS'
# comment
mise.jdx.dev
mise-versions.jdx.dev
tuf-repo-cdn.sigstore.dev
tuf-repo.github.com
dl.google.com
mise-java.jdx.dev
downloads.sqlc.dev
HOSTS
mkdir -p "$tmp/bare" # a checkout with no hosts file contributes nothing
echo "mise.run mise.jdx.dev mise-versions.jdx.dev tuf-repo-cdn.sigstore.dev tuf-repo.github.com dl.google.com" > "$tmp/env-missing"
expect 1 'skift needs downloads.sqlc.dev' "missing host" "$skill/check-hosts.sh" "$tmp/env-missing" "$tmp/skift" "$tmp/bare"
expect 1 'skift needs mise-java.jdx.dev' "missing second host" "$skill/check-hosts.sh" "$tmp/env-missing" "$tmp/skift"
printf '%s\n' mise.run mise.jdx.dev mise-versions.jdx.dev tuf-repo-cdn.sigstore.dev tuf-repo.github.com dl.google.com mise-java.jdx.dev downloads.sqlc.dev > "$tmp/env-full"
expect 0 '^PASS' "all hosts allowed" "$skill/check-hosts.sh" "$tmp/env-full" "$tmp/skift" "$tmp/bare"
expect 0 'allowed but named by no repo: mise.run' "extra host is a note" "$skill/check-hosts.sh" "$tmp/env-full" "$tmp/skift"

exit "$fail"
