#!/usr/bin/env bash
# Every MCP server in claude/mcp-servers.jsonc and every marketplace in claude/marketplaces.jsonc
# must carry an explicit "excludeRoles" array, [] meaning it runs on every role. Omitting the key
# is what let qmd, codebase-memory-mcp and the skift plugin land on claude-code-remote, where they
# failed at session start. The key also has to be an array of known roles, so a typo can't
# silently exclude nothing.
#
# claude/stacks/*.jsonc may carry the key too. There it is optional, but still has to be valid.
#
# Usage: scripts/test-exclude-roles.sh [manifest.jsonc...]  (default: the two real manifests)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
source ./functions.sh

roles='["home","work","work-coder","container","claude-code-remote","coi-host"]'
[ "$#" -gt 0 ] || set -- claude/mcp-servers.jsonc claude/marketplaces.jsonc
fail=0

for file in "$@"; do
  # Entries live under "servers" or "marketplaces", whichever the file has.
  problems=$(read_json "$file" | jq -r --argjson roles "$roles" '
    ((.servers // {}) + (.marketplaces // {})) | to_entries[]
    | .key as $k | (.value.excludeRoles) as $x
    | if $x == null then "\($k): no \"excludeRoles\" (use [] to run on every role)"
      elif ($x | type) != "array" then "\($k): \"excludeRoles\" must be an array"
      else ($x[] | select(. as $r | $roles | index($r) | not) | "\($k): unknown role \"\(.)\"") end')
  if [ -n "$problems" ]; then
    while IFS= read -r line; do
      echo "FAIL: $file: $line" >&2
    done <<< "$problems"
    fail=1
  fi
done

for file in claude/stacks/*.jsonc; do
  if ! read_json "$file" | jq -e --argjson roles "$roles" '(.excludeRoles // []) | type == "array" and (. - $roles == [])' > /dev/null; then
    echo "FAIL: $file: \"excludeRoles\" must be an array of known roles" >&2
    fail=1
  fi
done

[ "$fail" -eq 0 ] && echo "ok: every MCP server and marketplace states which roles it skips"
exit "$fail"
