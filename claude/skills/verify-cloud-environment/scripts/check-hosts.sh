#!/usr/bin/env bash
# Run by the session that starts the check. The environment's network allowlist lives in the
# account, not in git (ADR 0077), so nothing else notices when a repo starts needing a host the
# environment does not allow. Compares the hosts each checkout's .claude/cloud/hosts.txt names
# with the hosts get_environment reports.
#
# Usage: check-hosts.sh ENV_HOSTS REPO_DIR...
#   ENV_HOSTS  file of the environment's allowed hosts, whitespace or newline separated ("-" = stdin)
#   REPO_DIR   a checkout; one without .claude/cloud/hosts.txt contributes nothing
# Exit: 0 PASS (extras in the environment are only noted), 1 FAIL (a needed host is not allowed).
set -euo pipefail

[ $# -ge 2 ] || {
  echo "usage: check-hosts.sh ENV_HOSTS REPO_DIR..." >&2
  exit 2
}
env_file="$1"
shift
allowed="$(cat "$env_file" | tr -s ' \t' '\n\n' | sed '/^$/d' | sort -u)"

needed="" # lines of "host repo"
for repo in "$@"; do
  f="$repo/.claude/cloud/hosts.txt"
  [ -f "$f" ] || continue
  while read -r host; do
    needed+="$host $(basename "$repo")"$'\n'
  done < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$f")
done

fail=0
while read -r host repo; do
  [ -n "$host" ] || continue
  if ! grep -qxF "$host" <<< "$allowed"; then
    echo "FAIL: $repo needs $host and the environment does not allow it"
    fail=1
  fi
done <<< "$needed"

extras="$(comm -23 <(echo "$allowed") <(cut -d' ' -f1 <<< "$needed" | sort -u) | tr '\n' ' ')"
[ -z "${extras// /}" ] || echo "note: allowed but named by no repo: $extras"
[ "$fail" = 0 ] && echo "PASS: every host the repos name is allowed"
exit "$fail"
