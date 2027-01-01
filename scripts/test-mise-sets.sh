#!/usr/bin/env bash
# Every role-gated mise tool set (config/mise/<set>/*.toml) needs four things that nothing else
# ties together: a link_tool_set call in miseconfig.sh, a .gitignore line for its generated
# conf.d link, renovate coverage of the set dir, and a basename no other file in conf.d/ or a
# set uses (the links share one directory). Each missing piece fails quietly on a role you
# weren't testing. Each set also needs a row in doc/architecture.md's "mise tool sets by role"
# matrix, which records which roles it applies to and why, and every row there must name a real set.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
fail=0
bad() {
  echo "FAIL: $*" >&2
  fail=1
}

matrix_doc=doc/architecture.md
matrix_heading='### mise tool sets by role'
# First cell of each body row of the first table after the heading, backticks and trailing / dropped.
matrix_sets="$(awk -v h="$matrix_heading" '
  $0 == h { found = 1; next }
  found && /^\|/ { in_table = 1; if (++row > 2) { split($0, c, "|"); gsub(/[ `]/, "", c[2]); sub(/\/$/, "", c[2]); print c[2] }; next }
  in_table { exit }
' "$matrix_doc")"
[ -n "$matrix_sets" ] || bad "$matrix_doc has no table under '$matrix_heading'"
for set_name in $matrix_sets; do
  [ "$set_name" != conf.d ] && [ -d "config/mise/$set_name" ] \
    || bad "$matrix_doc's role matrix has a row for '$set_name', which is not a set under config/mise/"
done

declare -A seen
for f in config/mise/conf.d/*.toml; do
  [ -f "$f" ] && git ls-files --error-unmatch "$f" > /dev/null 2>&1 && seen[$(basename "$f")]="$f"
done

for dir in config/mise/*/; do
  set_name="$(basename "$dir")"
  [ "$set_name" = conf.d ] && continue
  grep -q "^link_tool_set $set_name " miseconfig.sh \
    || bad "miseconfig.sh has no 'link_tool_set $set_name <predicate>' call for $dir"
  grep -q "(conf\\\\\\\\.d|[^)]*\\b$set_name\\b" renovate.json \
    || bad "renovate.json's mise managerFilePatterns does not cover $set_name"
  grep -qxF "$set_name" <<< "$matrix_sets" \
    || bad "$matrix_doc's role matrix has no row for $dir: add one saying which roles get it and why"
  for f in "$dir"*.toml; do
    [ -f "$f" ] || continue
    name="$(basename "$f")"
    grep -qxF "config/mise/conf.d/$name" .gitignore \
      || bad ".gitignore lacks config/mise/conf.d/$name (the link for $f)"
    [ -z "${seen[$name]:-}" ] || bad "$f and ${seen[$name]} share a basename, so their conf.d links collide"
    seen[$name]="$f"
  done
done

[ "$fail" -eq 0 ] && echo "ok: every mise tool set is linked, ignored, covered by renovate, collision-free and in the role matrix"
exit "$fail"
