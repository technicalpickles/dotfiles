#!/usr/bin/env bash
# bin/sync-push against a local bare origin: what it pushes, what it prints, and that a
# conflict or an unfinished merge is left alone. Everything happens in a temp dir.
set -uo pipefail

tool="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/bin/sync-push"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t
git config --global user.email t@t
git config --global init.defaultBranch main

fail=0
expect() {
  if [ "$2" = "$3" ]; then
    echo "ok: $1"
  else
    echo "FAIL: $1: got '$2', expected '$3'"
    fail=1
  fi
}

commit() { # commit <clone> <file> <content>
  echo "$3" > "$dir/$1/$2"
  git -C "$dir/$1" add "$2"
  git -C "$dir/$1" commit -qm "$1 $2"
}
remote_sha() { git --git-dir="$dir/origin.git" rev-parse "$1"; }

# Fresh origin plus two clones, mine and other, both at one commit on main.
setup() {
  dir="$(mktemp -d "$tmp/case.XXXXXX")"
  git init -q --bare "$dir/origin.git"
  git clone -q "$dir/origin.git" "$dir/mine" 2> /dev/null
  commit mine base 1
  git -C "$dir/mine" push -q origin main
  git clone -q "$dir/origin.git" "$dir/other"
  cd "$dir/mine" || exit 1
}
run() {
  out="$("$tool" "$@" 2>&1)"
  rc=$?
}

setup
commit mine a 1
commit other b 1
git -C "$dir/other" push -q origin main
mine="$(git rev-parse --short HEAD)"
run
expect "a race exits 0" "$rc" 0
expect "a race prints one line naming my commit" "$out" "pushed $mine to origin/main"
expect "a race lands the merge" "$(remote_sha main)" "$(git rev-parse HEAD)"
git merge-base --is-ancestor origin/main HEAD && git cat-file -e HEAD:b
expect "a race keeps the other push" "$?" 0

setup
git switch -qc new-branch
commit mine a 1
run
expect "a first push creates the branch" "$rc $(remote_sha new-branch)" "0 $(git rev-parse HEAD)"

setup
git switch -qc feature
commit mine a 1
run origin main
expect "a named branch gets HEAD, as the output says" "$rc $(remote_sha main)" "0 $(git rev-parse HEAD)"

setup
commit mine same mine
commit other same other
git -C "$dir/other" push -q origin main
before="$(git rev-parse HEAD) $(remote_sha main)"
run
expect "a conflict exits nonzero" "$rc" 1
expect "a conflict moves neither side" "$(git rev-parse HEAD) $(remote_sha main)" "$before"
expect "a conflict leaves a clean tree" "$(git status --porcelain)" ""

setup
git switch -qc side
commit mine same side
git switch -q main
commit mine same main
commit other b 1
git -C "$dir/other" push -q origin main
git merge side > /dev/null 2>&1
echo resolved > same
git add same
run
expect "an unfinished merge is refused" "$rc" 1
expect "an unfinished merge keeps its resolution" "$(cat same) $(git rev-parse -q --verify MERGE_HEAD)" "resolved $(git rev-parse side)"

exit "$fail"
