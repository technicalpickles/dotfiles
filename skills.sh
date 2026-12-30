#!/usr/bin/env bash

set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=./functions.sh
source ./functions.sh

echo "🧩 configuring agent skills"

mkdir -p "$HOME/.agents"
if [ "$DOTPICKLES_ROLE" = "claude-code-remote" ]; then
  # `skills add` rewrites the lock's timestamps on every run. Copy it so the
  # tracked file stays clean in a cloud checkout (the stop hook flags dirty trees).
  rm -f "$HOME/.agents/.skill-lock.json" # may be a symlink into the repo from an earlier run
  cp "$DIR/agents/.skill-lock.json" "$HOME/.agents/.skill-lock.json"
else
  link "agents/.skill-lock.json" "$HOME/.agents/.skill-lock.json"
fi

if ! command -v npx &> /dev/null; then
  echo "  ⚠ npx not found, skipping skill restoration"
  exit 0
fi

LOCK_FILE="$HOME/.agents/.skill-lock.json"

# A source that fails to install must not stop the rest, so each add is guarded and its source
# recorded here. The loops read a here-string, not a pipe, so they run in this shell and the list
# survives them.
failed=()

# Restore GitHub-sourced skills (simple: one skill per source)
# One add per source, naming the locked skills with -s: `add <source> -y` alone installs the whole
# repo. </dev/null because npx reads stdin, so without it the first add eats the rest of this pipe
# and later sources never install.
github_groups=$(jq -r '
  [.skills | to_entries[] | select(.value.sourceType == "github")]
  | group_by(.value.source)[]
  | { source: .[0].value.source, skills: [.[].key] }
  | @json
' "$LOCK_FILE")
while read -r group; do
  [ -n "$group" ] || continue # a here-string of nothing is still one empty line
  source=$(echo "$group" | jq -r '.source')
  mapfile -t skill_names < <(echo "$group" | jq -r '.skills[]')

  skill_flags=""
  for name in "${skill_names[@]}"; do
    skill_flags="$skill_flags -s $name"
  done

  echo "  📦 installing ${#skill_names[@]} skills from $source (github)"
  # shellcheck disable=SC2086
  npx -y skills add "$source" $skill_flags -g -y < /dev/null || failed+=("$source")
done <<< "$github_groups"

# Restore git-sourced skills (grouped by sourceUrl, with -s flags per skill)
# Skip LFS smudge since remote repos may have LFS objects we don't need
git_groups=$(jq -r '
  [.skills | to_entries[] | select(.value.sourceType == "git")]
  | group_by(.value.sourceUrl)[]
  | { url: .[0].value.sourceUrl, skills: [.[].key] }
  | @json
' "$LOCK_FILE")
while read -r group; do
  [ -n "$group" ] || continue # a here-string of nothing is still one empty line
  url=$(echo "$group" | jq -r '.url')
  mapfile -t skill_names < <(echo "$group" | jq -r '.skills[]')

  skill_flags=""
  for name in "${skill_names[@]}"; do
    skill_flags="$skill_flags -s $name"
  done

  echo "  📦 installing ${skill_names[*]} from $url"
  # shellcheck disable=SC2086
  GIT_LFS_SKIP_SMUDGE=1 npx -y skills add "$url" $skill_flags -g -y < /dev/null || failed+=("$url")
done <<< "$git_groups"

echo

if [ "${#failed[@]}" -gt 0 ]; then
  echo "  ⚠ ${#failed[@]} skill sources failed to install:"
  printf '    %s\n' "${failed[@]}"
  exit 1
fi
