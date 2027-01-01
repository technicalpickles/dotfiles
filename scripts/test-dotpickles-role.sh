#!/usr/bin/env bash
# The role is picked in four places that must agree: dotpickles_detect_role in functions.sh,
# home/.bashrc, home/.zshenv and config/fish/conf.d/dotpickles-role.fish (ADR 0081). Each runs
# here with a temporary HOME and stub hostname/scutil/hostnamectl, and must say the same role:
#
#   - the cloud, Coder and container signals win over ~/.config/dotpickles-role
#   - the file wins over the name, both ways; a missing, empty or unknown value is ignored
#   - the name is scutil's LocalHostName where scutil exists, never `hostname` (reverse DNS
#     gave a home Mac a stale josh-nichols- name); with no scutil it is `hostname`
#   - install.sh's --role writes the file for home and work only
#
# A shell that isn't installed is skipped, and the skip says so.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [ -f /.dockerenv ]; then
  echo "SKIP: /.dockerenv exists, so every shell would say container before it reached the file or the name"
  exit 0
fi

home="$tmp/home"
mkdir -p "$home/.config"
role_file="$home/.config/dotpickles-role"

# Stubs read STUB_HOSTNAME / STUB_LOCALHOSTNAME. mac/ has scutil, linux/ doesn't. grep is
# stubbed to fail so a container host's /proc/1/cgroup can't turn the run into "container".
mkdir -p "$tmp/mac" "$tmp/linux"
for d in mac linux; do
  printf '#!/bin/sh\necho "$STUB_HOSTNAME"\n' > "$tmp/$d/hostname"
  printf '#!/bin/sh\nexit 1\n' > "$tmp/$d/hostnamectl"
  printf '#!/bin/sh\nexit 1\n' > "$tmp/$d/grep"
done
printf '#!/bin/sh\n[ "$1 $2" = "--get LocalHostName" ] && echo "$STUB_LOCALHOSTNAME"\n' > "$tmp/mac/scutil"
chmod +x "$tmp"/mac/* "$tmp"/linux/*

fail=0

# role_of <shell> <platform> [VAR=value...]: print the role that shell picks.
role_of() {
  local shell="$1" platform="$2"
  shift 2
  local cmd
  case "$shell" in
    functions) cmd='source ./functions.sh; echo "$DOTPICKLES_ROLE"' ;;
    bash) cmd='source ./home/.bashrc; echo "$DOTPICKLES_ROLE"' ;;
    zsh) cmd='source ./home/.zshenv; echo "$DOTPICKLES_ROLE"' ;;
    fish) cmd='source config/fish/conf.d/dotpickles-role.fish; echo $DOTPICKLES_ROLE' ;;
  esac
  local bin=bash
  case "$shell" in zsh | fish) bin="$shell" ;; esac
  bin="$(command -v "$bin")"
  # A Mac's own scutil is in /usr/sbin, so the PATH without scutil leaves it off, and
  # DOTPICKLES_SCUTIL (the fallback path) points at the stub, or at nothing for "linux".
  local path="$tmp/$platform:$PATH" scutil_fallback=/nonexistent/scutil
  case "$platform" in
    linux) path="$tmp/linux:/usr/bin:/bin" ;;
    macnopath)
      path="$tmp/linux:/usr/bin:/bin"
      scutil_fallback="$tmp/mac/scutil"
      ;;
  esac
  local args=(-c "$cmd")
  [ "$shell" = fish ] && args=(--no-config -c "$cmd")
  (
    cd "$root" || exit 1
    env -u DOTPICKLES_ROLE -u CODER -u CLAUDE_CODE_REMOTE -u DOCKER_BUILD \
      HOME="$home" PATH="$path" DOTPICKLES_SCUTIL="$scutil_fallback" "$@" "$bin" "${args[@]}" 2> /dev/null | tail -n 1
  )
}

# expect <expected> <file contents|-> <platform> [VAR=value...]: every shell must agree.
# "-" means no file.
expect() {
  local expected="$1" contents="$2" platform="$3"
  shift 3
  rm -f "$role_file"
  [ "$contents" = - ] || printf '%s\n' "$contents" > "$role_file"
  local shell got
  for shell in functions bash zsh fish; do
    if [ "$shell" = zsh ] || [ "$shell" = fish ]; then
      command -v "$shell" > /dev/null 2>&1 || continue
    fi
    got="$(role_of "$shell" "$platform" "$@")"
    if [ "$got" != "$expected" ]; then
      echo "FAIL: $shell: want $expected, got '$got' (file: $contents; platform: $platform; $*)" >&2
      fail=1
    fi
  done
}

for shell in zsh fish; do
  command -v "$shell" > /dev/null 2>&1 || echo "SKIP: $shell is not installed, so its copy of the role check isn't tested here"
done

old=STUB_HOSTNAME=josh-nichols-OLD.localdomain

# The stale reverse-DNS hostname is ignored where scutil exists.
expect home - mac "$old" STUB_LOCALHOSTNAME=MacBook-Air
expect work - mac "$old" STUB_LOCALHOSTNAME=josh-nichols-ABC
expect home - mac STUB_HOSTNAME=josh-nichols-X STUB_LOCALHOSTNAME=
# scutil is still used when /usr/sbin isn't on PATH (LaunchAgents), never `hostname`.
expect home - macnopath "$old" STUB_LOCALHOSTNAME=MacBook-Air
expect work - macnopath STUB_HOSTNAME=x STUB_LOCALHOSTNAME=josh-nichols-ABC
expect home home macnopath "$old" STUB_LOCALHOSTNAME=josh-nichols-ABC
# With no scutil the name is `hostname`.
expect work - linux "$old"
expect home - linux STUB_HOSTNAME=devbox

# The file beats the name in both directions; unknown, empty and padded values.
expect home home mac "$old" STUB_LOCALHOSTNAME=josh-nichols-ABC
expect work work mac "$old" STUB_LOCALHOSTNAME=MacBook-Air
expect home home mac STUB_HOSTNAME=x STUB_LOCALHOSTNAME=josh-nichols-ABC
expect work '  work  ' mac STUB_HOSTNAME=x STUB_LOCALHOSTNAME=MacBook-Air
expect home bogus mac "$old" STUB_LOCALHOSTNAME=MacBook-Air
expect work bogus mac STUB_HOSTNAME=x STUB_LOCALHOSTNAME=josh-nichols-ABC
expect home '' mac "$old" STUB_LOCALHOSTNAME=MacBook-Air
expect home coi-host mac "$old" STUB_LOCALHOSTNAME=MacBook-Air

# Cloud, Coder and container win over the file.
expect claude-code-remote home mac CLAUDE_CODE_REMOTE=true STUB_HOSTNAME=x STUB_LOCALHOSTNAME=MacBook-Air
expect work-coder home mac CODER=true STUB_HOSTNAME=x STUB_LOCALHOSTNAME=MacBook-Air
expect container work mac DOCKER_BUILD=1 STUB_HOSTNAME=x STUB_LOCALHOSTNAME=josh-nichols-ABC

# install.sh writes the file only for --role home|work. The rest of install.sh is not run: it
# is cut before its first guard.
install_head="$tmp/install-head.sh"
sed -n '1,/^# Guard: non-interactive/p' "$root/install.sh" > "$install_head"
write_with() {
  rm -f "$role_file"
  (cd "$root" && env -u DOTPICKLES_ROLE HOME="$home" PATH="$tmp/linux:$PATH" STUB_HOSTNAME=x \
    bash "$install_head" "$@" > /dev/null 2>&1)
}
check_file() { # <description> <expected contents or ->
  local got=-
  [ -f "$role_file" ] && got="$(cat "$role_file")"
  if [ "$got" != "$2" ]; then
    echo "FAIL: install.sh $1: file is '$got', want '$2'" >&2
    fail=1
  fi
}
write_with --role home && check_file "--role home" home
write_with --role work && check_file "--role work" work
write_with --role=work && check_file "--role=work" work
write_with --role claude-code-remote && check_file "--role claude-code-remote" -
write_with --role container && check_file "--role container" -
write_with --yes && check_file "no --role" -

if [ "$fail" -eq 0 ]; then
  echo "dotpickles role: ok"
fi
exit "$fail"
