#!/usr/bin/env bash
# Runs shellcheck at warning severity over every tracked shell script: a .sh or .bash file, or one
# whose shebang names bash or sh. zsh and fish files are left out, shellcheck can't parse them.
# The shellcheck binary comes from the repo's mise.toml (`mise install`); .shellcheckrc holds the exclusions.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

command -v shellcheck > /dev/null || {
  echo "FAIL: shellcheck not on PATH; run 'mise install' in this repo"
  exit 1
}

files=()
while IFS= read -r f; do
  [ -f "$f" ] || continue
  case "$f" in
    *.sh | *.bash) files+=("$f") ;;
    *)
      first=""
      IFS= read -r first < "$f" || true
      [[ "$first" =~ ^\#!.*[/\ ](ba)?sh(\ |$) ]] && files+=("$f")
      ;;
  esac
done < <(git ls-files)

# Batches across cores: one process over every file takes about 8s, this about 2.
printf '%s\0' "${files[@]}" | xargs -0 -n 8 -P "$(getconf _NPROCESSORS_ONLN)" shellcheck --severity=warning "$@"
echo "ok: ${#files[@]} scripts pass shellcheck $(shellcheck --version | awk '/^version/ {print $2}')"
