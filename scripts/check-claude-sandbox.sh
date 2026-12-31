#!/usr/bin/env bash
# Checks the `sandbox` block of Claude role/stack files against the one list of known keys below.
# claudeconfig.sh runs it before it writes any settings, so a wrong type or a misspelled key fails
# here, naming the file and the key, instead of reaching settings.json or a jq merge.
#
# Usage: scripts/check-claude-sandbox.sh file.jsonc...
# A file with no `sandbox` passes. Exits non-zero if any file has a problem.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/functions.sh"

# Known sandbox keys and their types. A key meant to be accepted goes here, and in the merge in
# claudeconfig.sh generate_settings if it needs more than a deep merge.
known='{
  "enabled": "boolean",
  "autoAllowBashIfSandboxed": "boolean",
  "enableWeakerNetworkIsolation": "boolean",
  "network.allowAllUnixSockets": "boolean",
  "network.allowLocalBinding": "boolean",
  "network.allowedDomains": "strings",
  "network.allowMachLookup": "strings",
  "filesystem.allowWrite": "strings",
  "filesystem.allowRead": "strings"
}'

fail=0
for file in "$@"; do
  json=$(read_json "$file") || {
    echo "FAIL: $file: could not parse" >&2
    fail=1
    continue
  }
  problems=$(jq -r --argjson known "$known" '
    def describe: if type == "array" then "a list" else "a \(type)" end;
    def flat:
      to_entries[]
      | if (.key == "network" or .key == "filesystem") and (.value | type) == "object"
        then .key as $g | .value | to_entries[] | .key = "\($g).\(.key)"
        else . end;
    def problem:
      if $known[.key] == null then
        "unknown key \"sandbox.\(.key)\" (if it is meant, add it to `known` in scripts/check-claude-sandbox.sh)"
      elif $known[.key] == "boolean" and (.value | type) != "boolean" then
        "\"sandbox.\(.key)\" must be true or false, got \(.value | describe): \(.value | tojson)"
      elif $known[.key] == "strings" and (.value | type) != "array" then
        "\"sandbox.\(.key)\" must be a list of strings, got \(.value | describe): \(.value | tojson)"
      elif $known[.key] == "strings" and (.value | any(type != "string")) then
        "\"sandbox.\(.key)\" must be a list of strings, but has a non-string entry: \(.value | tojson)"
      else empty end;
    if has("sandbox") | not then empty
    elif (.sandbox | type) != "object" then "\"sandbox\" must be an object, got \(.sandbox | describe)"
    else .sandbox | flat | problem end' <<< "$json") || {
    echo "FAIL: $file: could not check sandbox" >&2
    fail=1
    continue
  }
  if [ -n "$problems" ]; then
    while IFS= read -r line; do
      echo "FAIL: $file: $line" >&2
    done <<< "$problems"
    fail=1
  fi
done
exit "$fail"
