#!/usr/bin/env bash
# Verify which GitHub token git and gh get on Coder: the personal PAT for
# technicalpickles/* (or a checkout's pickles.githubToken override), the Coder
# App token for everything else, and the Coder token everywhere when no PAT is
# stored. Runs in CI and locally.
#
# Usage:
#   ./scripts/test-github-token-routing.sh
#
# Runs this checkout's bin/gh, bin/git-credential-personal-github and
# bin/personal-github-token for real. Only decryption is stubbed (a fake
# `mise` that prints "PAT"), and the real gh is a stub that prints the
# GH_TOKEN it was given, or "coder" for none.

set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT

export HOME="$TEST_DIR/home"
export GIT_CONFIG_NOSYSTEM=1
unset GH_TOKEN GITHUB_TOKEN GH_REPO GIT_ASKPASS SSH_ASKPASS
export GIT_TERMINAL_PROMPT=0
mkdir -p "$HOME/.config/fnox" "$TEST_DIR/bin" "$TEST_DIR/realgh" "$TEST_DIR/repos"

for f in gh git-credential-personal-github personal-github-token; do
  cp "$DIR/bin/$f" "$TEST_DIR/bin/$f"
done
# shellcheck disable=SC2016
printf '#!/usr/bin/env bash\n[[ -e $HOME/decrypt-fails ]] && exit 1\necho PAT\n' > "$TEST_DIR/bin/mise"
# shellcheck disable=SC2016 # stubs: expand when they run, not here
printf '#!/usr/bin/env bash\necho "${GH_TOKEN:-coder}"\n' > "$TEST_DIR/realgh/gh"
# shellcheck disable=SC2016
printf '#!/usr/bin/env bash\n[[ $1 == get ]] && printf "username=x-access-token\\npassword=coder\\n"\n' > "$TEST_DIR/bin/coder-helper"
chmod +x "$TEST_DIR"/bin/* "$TEST_DIR/realgh/gh"
export PATH="$TEST_DIR/bin:$TEST_DIR/realgh:$PATH"

# The helper chain gitconfig.sh writes on work-coder.
git config --global --add credential.https://github.com.helper "!$TEST_DIR/bin/git-credential-personal-github"
git config --global --add credential.https://github.com.helper "!$TEST_DIR/bin/coder-helper"
git config --global credential.https://github.com.useHttpPath true

repo() {
  git init -q "$TEST_DIR/repos/$1"
  git -C "$TEST_DIR/repos/$1" remote add origin "$2"
}
repo personal https://github.com/technicalpickles/dotfiles.git
repo personal-ssh git@github.com:technicalpickles/dotfiles.git
repo gusto https://github.com/Gusto/pickleton.git
repo gusto-opted-in https://github.com/Gusto/pickleton.git
git -C "$TEST_DIR/repos/gusto-opted-in" config pickles.githubToken personal
repo personal-opted-out https://github.com/technicalpickles/dotfiles.git
git -C "$TEST_DIR/repos/personal-opted-out" config pickles.githubToken coder
mkdir -p "$TEST_DIR/repos/none"
# Forks: gh defaults to upstream, so the token must follow upstream, not origin,
# unless `gh repo set-default` marked a remote.
repo personal-fork-of-gusto https://github.com/technicalpickles/pickleton.git
git -C "$TEST_DIR/repos/personal-fork-of-gusto" remote add upstream https://github.com/Gusto/pickleton.git
repo gusto-fork-of-personal https://github.com/Gusto/dotfiles.git
git -C "$TEST_DIR/repos/gusto-fork-of-personal" remote add upstream https://github.com/technicalpickles/dotfiles.git
repo fork-set-default https://github.com/technicalpickles/pickleton.git
git -C "$TEST_DIR/repos/fork-set-default" remote add upstream https://github.com/Gusto/pickleton.git
git -C "$TEST_DIR/repos/fork-set-default" config remote.origin.gh-resolved base

failures=0
check() {
  local want=$1 got=$2 label=$3
  if [[ $got == "$want" ]]; then
    printf '  ok    %-5s %s\n' "$want" "$label"
  else
    printf '  FAIL  want %s, got %s: %s\n' "$want" "$got" "$label"
    failures=$((failures + 1))
  fi
}

# gh_case WANT DIR ARGS...
gh_case() {
  local want=$1 dir=$2
  shift 2
  check "$want" "$(cd "$TEST_DIR/repos/$dir" && gh "$@" 2>&1)" "[$dir] gh $*"
}

# git_case WANT DIR OWNER/REPO
git_case() {
  local got
  got=$(cd "$TEST_DIR/repos/$2" \
    && printf 'protocol=https\nhost=github.com\npath=%s.git\n\n' "$3" \
    | git credential fill 2>&1 | sed -n 's/^password=//p')
  check "$1" "$got" "[$2] git credential for $3"
}

# run_all P: P is what the personal cases should get ("PAT", or "coder" with
# no PAT stored).
run_all() {
  local P=$1
  echo "gh:"
  gh_case "$P" personal pr create --fill
  gh_case "$P" personal-ssh pr list
  gh_case coder gusto pr list
  gh_case coder personal pr list -R Gusto/pickleton
  gh_case coder personal pr list --repo=github.com/Gusto/pickleton
  gh_case "$P" gusto pr list -R technicalpickles/dotfiles
  gh_case "$P" gusto pr list -Rtechnicalpickles/dotfiles
  gh_case "$P" gusto pr view https://github.com/technicalpickles/dotfiles/pull/149
  gh_case coder personal pr view https://github.com/Gusto/pickleton/pull/1
  gh_case "$P" gusto api repos/technicalpickles/dotfiles
  gh_case "$P" gusto api /repos/technicalpickles/dotfiles/pulls
  gh_case "$P" none repo clone technicalpickles/dotfiles
  gh_case "$P" personal api graphql -f query=x
  gh_case coder gusto pr create --body "ports technicalpickles/dotfiles#149"
  gh_case coder gusto pr comment 3 --body "see technicalpickles/dotfiles"
  gh_case coder personal auth status
  gh_case coder none pr list
  gh_case "$P" gusto-opted-in pr list
  gh_case coder personal-opted-out pr list
  GH_REPO=technicalpickles/dotfiles gh_case "$P" gusto pr list
  gh_case coder personal-fork-of-gusto pr list
  gh_case "$P" gusto-fork-of-personal pr list
  gh_case "$P" fork-set-default pr list
  GH_TOKEN=CALLER gh_case CALLER personal pr list

  echo "git:"
  git_case "$P" personal technicalpickles/dotfiles
  git_case "$P" gusto technicalpickles/dotfiles
  git_case "$P" none TechnicalPickles/dotfiles
  git_case coder personal Gusto/pickleton
  git_case coder gusto Gusto/pickleton
  git_case "$P" gusto-opted-in Gusto/pickleton
  git_case coder personal-opted-out technicalpickles/dotfiles
}

echo "== PAT stored"
touch "$HOME/.config/fnox/personal-github.toml"
run_all PAT

echo "== no PAT stored: everything gets the Coder token"
rm "$HOME/.config/fnox/personal-github.toml"
run_all coder

echo "== PAT stored but decryption fails: fail closed, never the Coder token"
touch "$HOME/.config/fnox/personal-github.toml" "$HOME/decrypt-fails"
got=$(
  cd "$TEST_DIR/repos/personal" && gh pr list 2>&1
  echo "exit=$?"
)
check "gh: couldn't decrypt the personal GitHub PAT (personal-github-token); not falling back to the Coder token
exit=1" "$got" "[personal] gh pr list"
got=$(cd "$TEST_DIR/repos/personal" \
  && printf 'protocol=https\nhost=github.com\npath=technicalpickles/dotfiles.git\n\n' \
  | git credential fill 2>&1 | grep -c '^password=')
check 0 "$got" "[personal] git credential for technicalpickles/dotfiles stops (quit=1)"
git_case coder gusto Gusto/pickleton

if [[ $failures -gt 0 ]]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all passed"
