#!/usr/bin/env bash
# link_steading_skills must follow a skill whose source moved, whether the old path still resolves
# (the brined-almanac -> brinestead rename left a temporary symlink there) or is gone, and must
# leave a link or directory the user made some other way alone.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

export HOME="$tmp/home"
# shellcheck disable=SC2034 # ROLE is read by the function eval'd below
ROLE=home
# The function alone: running all of claudeconfig.sh needs claude, jq and the network.
eval "$(sed -n '/^link_steading_skills() {/,/^}/p' "$root/claudeconfig.sh")"

new="$HOME/github.com/technicalpickles/brinestead/.claude/skills"
old="$HOME/github.com/technicalpickles/brined-almanac/.claude/skills"
mill="$HOME/github.com/steading-ai/mill/plugin/mill/skills/mill"
for d in "$new/almanac-lead" "$new/mill-lead" "$new/review-batch" "$old/almanac-lead" "$mill"; do
  mkdir -p "$d"
  touch "$d/SKILL.md"
done
mkdir -p "$HOME/.claude/skills" "$HOME/mine/mill-skill" "$HOME/mine/dir"

ln -s "$old/almanac-lead" "$HOME/.claude/skills/almanac-lead"               # old path still resolves
ln -s "$tmp/gone/.claude/skills/mill-lead" "$HOME/.claude/skills/mill-lead" # old path is gone
ln -s "$HOME/mine/mill-skill" "$HOME/.claude/skills/mill"                   # hand-made

link_steading_skills > "$tmp/out" 2>&1

for n in almanac-lead mill-lead review-batch; do
  [ "$(readlink "$HOME/.claude/skills/$n")" = "$new/$n" ] || bad "$n not linked to its source: $(readlink "$HOME/.claude/skills/$n")"
done
[ "$(readlink "$HOME/.claude/skills/mill")" = "$HOME/mine/mill-skill" ] || bad "hand-made mill link was changed"

# A real directory at the target is also left alone.
rm "$HOME/.claude/skills/mill"
mkdir "$HOME/.claude/skills/mill"
link_steading_skills > "$tmp/out" 2>&1
[ -d "$HOME/.claude/skills/mill" ] && [ ! -L "$HOME/.claude/skills/mill" ] || bad "real directory was replaced"

if [ "$fail" != 0 ]; then
  cat "$tmp/out"
  exit 1
fi
echo "ok"
