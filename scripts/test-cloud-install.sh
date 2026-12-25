#!/usr/bin/env bash
# The claude-code-remote install links only what a cloud session uses, and leaves
# ~/.gitconfig a real file the platform can read (#213, ADR 0080).
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export DIR
cd "$DIR" || exit 1
HOME="$(mktemp -d)"
export HOME
trap 'rm -rf "$HOME"' EXIT
export DOTPICKLES_YES=1 DOTPICKLES_ROLE=claude-code-remote
unset GIT_CONFIG_GLOBAL XDG_CONFIG_HOME
source ./functions.sh

fail=0
expect() {
  if [ "$2" != "$3" ]; then
    echo "FAIL: $1 is '$2', expected '$3'"
    fail=1
  fi
}

links_in() {
  local entry out=""
  for entry in "$1"/.[!.]* "$1"/*; do
    [ -L "$entry" ] && out="$out$(basename "$entry") "
  done
  echo "$out"
}

# What the cloud image ships.
git config --global user.name Claude
git config --global user.email noreply@anthropic.com
git config --global commit.gpgsign true
git config --global http.proxyAuthMethod basic

mkdir -p "$HOME/.config"
# Twice: a second run must not add duplicates.
for _ in 1 2; do
  link_directory_contents home > /dev/null
  link_directory_contents config > /dev/null
  ./gitconfig.sh > /dev/null || {
    echo "FAIL: gitconfig.sh"
    fail=1
  }
done

# The platform does this after setup, and again on every start.
git config --global user.name Claude
git config --global user.email noreply@anthropic.com

expect "home links" "$(links_in "$HOME")" ".gitignore "
expect "config links" "$(links_in "$HOME/.config")" "mise "
[ -L "$HOME/.gitconfig" ] && {
  echo "FAIL: ~/.gitconfig is a symlink"
  fail=1
}
expect "user.name" "$(git config --global --includes user.name)" "$(git config --file home/.gitconfig.d/common user.name)"
expect "user.email" "$(git config --global --includes user.email)" "$(git config --file home/.gitconfig.d/home-identity user.email)"
expect "commit.gpgsign" "$(git config --global --includes commit.gpgsign)" true
# GitHub verifies the platform's signature only for this committer.
ident() { env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL git -C "$HOME" var "$1" | sed 's/ [0-9]* [-+0-9]*$//'; }
expect "the committer" "$(ident GIT_COMMITTER_IDENT)" "Claude <noreply@anthropic.com>"
expect "the author" "$(ident GIT_AUTHOR_IDENT)" "$(git config --file home/.gitconfig.d/common user.name) <$(git config --file home/.gitconfig.d/home-identity user.email)>"
expect "core.fsmonitor" "$(git config --global --includes core.fsmonitor)" false
expect "push.default" "$(git config --global --includes push.default)" current
expect "the image's http.proxyAuthMethod" "$(git config --global http.proxyAuthMethod)" basic
expect "include count" "$(git config --global --get-all include.path | wc -l | tr -d ' ')" 3

# Every other role still gets the full set.
HOME="$HOME/other"
mkdir -p "$HOME"
DOTPICKLES_ROLE=container
link_directory_contents home > /dev/null
[ -L "$HOME/.gitconfig" ] && [ -L "$HOME/.tmux.conf" ] || {
  echo "FAIL: container lost its home links"
  fail=1
}

[ "$fail" -eq 0 ] && echo "PASS: cloud install"
exit "$fail"
