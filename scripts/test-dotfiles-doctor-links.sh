#!/usr/bin/env bash
# Tests dotfiles-doctor's link checks against what link_directory_contents and
# symlinks.sh make, in a temporary HOME. uname is faked as an arm64 Mac so the
# gost link is in play; launchctl and plutil are stubs, so only the link lines
# of the doctor's output are judged.
# The doctor prints paths with a literal ~, and the checks below match that text.
# shellcheck disable=SC2088
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

fail=0
bad() {
  echo "FAIL: $*"
  fail=1
}

mkdir -p "$tmp/fakebin" "$tmp/home"
cat > "$tmp/fakebin/uname" << 'STUB'
#!/bin/sh
case "$1" in
  -m) echo arm64 ;;
  *) echo Darwin ;;
esac
STUB
for stub in launchctl plutil; do
  printf '#!/bin/sh\nexit 1\n' > "$tmp/fakebin/$stub"
done
chmod +x "$tmp/fakebin"/*

export HOME="$tmp/home"
export PATH="$tmp/fakebin:$PATH"
export DOTPICKLES_ROLE=home DOTPICKLES_YES=1

# snapshot: every path under HOME with its link target, for comparing runs.
snapshot() { (cd "$HOME" && find . -printf '%p -> %l\n' | sort); }

# doctor: the doctor's output with colour stripped.
doctor() {
  "$root/bin/dotfiles-doctor" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
}

cd "$root" || exit 1

# The gost directory is real and already holds the right link, as on the home Mac.
mkdir -p "$HOME/.config/gost"
ln -s "$root/config/gost/agent-ssh-relay.yml" "$HOME/.config/gost/agent-ssh-relay.yml"
before_gost="$(readlink "$HOME/.config/gost/agent-ssh-relay.yml")"

run_links() {
  ./symlinks.sh --yes > "$tmp/links.out" 2>&1 || {
    bad "symlinks.sh failed"
    cat "$tmp/links.out"
  }
}

run_links
first="$(snapshot)"
run_links
[ "$first" = "$(snapshot)" ] || bad "a second linking changed the home"
[ -d "$HOME/.config/gost" ] && [ ! -L "$HOME/.config/gost" ] || bad "~/.config/gost is no longer a real directory"
[ "$(readlink "$HOME/.config/gost/agent-ssh-relay.yml")" = "$before_gost" ] || bad "the gost link was changed"
[ -e "$HOME/.config/ssh" ] && bad "~/.config/ssh was created"

# A fresh home: symlinks.sh makes the gost directory and link itself.
rm -rf "$HOME/.config/gost"
run_links
[ -L "$HOME/.config/gost/agent-ssh-relay.yml" ] || bad "symlinks.sh did not link the gost file"

# Link lines are the ✗ ones for ~ paths outside Library; the rest (tools, launchd) is not judged here.
out="$(doctor)"
if grep -E '^✗ ~/' <<< "$out" | grep -v '~/Library/' > /dev/null; then
  bad "doctor failed a link on a freshly linked home:"
  grep -E '^✗' <<< "$out"
fi
grep -q '~/.config/gost/agent-ssh-relay.yml -> linked correctly' <<< "$out" || bad "doctor did not pass the gost link"

# Break one link: the doctor must fail and name it.
rm "$HOME/.config/gost/agent-ssh-relay.yml"
out="$(doctor)"
grep -q '✗ ~/.config/gost/agent-ssh-relay.yml -> missing' <<< "$out" || bad "doctor did not name the missing gost link"
"$root/bin/dotfiles-doctor" > /dev/null 2>&1 && bad "doctor passed with a missing gost link"

ln -s /nowhere "$HOME/.config/gost/agent-ssh-relay.yml"
out="$(doctor)"
grep -q '✗ ~/.config/gost/agent-ssh-relay.yml -> points elsewhere' <<< "$out" || bad "doctor did not name the wrong gost link"
rm "$HOME/.config/gost/agent-ssh-relay.yml"
run_links

some="$(find "$HOME/.config" -maxdepth 1 -type l | sort | head -1)"
[ -n "$some" ] || bad "no config links found to break"
name="~/.config/$(basename "$some")"
rm "$some"
out="$(doctor)"
grep -qF "✗ $name -> missing" <<< "$out" || bad "doctor did not name the broken $name"

exit "$fail"
