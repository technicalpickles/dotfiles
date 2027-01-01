#!/usr/bin/env bash

running_macos() {
  [ "$(uname)" == Darwin ]
  return $?
}

running_arm64_macos() {
  running_macos && [ "$(uname -m)" = "arm64" ]
}

running_home_role() {
  [ "${DOTPICKLES_ROLE:-home}" = "home" ]
}

running_codespaces() {
  [ "$CODESPACES" = true ]
  return $?
}

command_available() {
  which "$1" > /dev/null 2>&1
}

# True when the system gitconfig sets a credential helper scoped to this URL,
# like a Coder workspace's `[credential "https://github.com"] helper = coder`
# in /etc/gitconfig. The platform owns that host's credentials then, so
# gitconfig.sh leaves it alone instead of resetting it to gh. Unscoped system
# helpers don't count: Homebrew's bare `credential.helper = osxkeychain` is
# the one the reset exists to get rid of.
system_owns_credentials_for() {
  git config --system --get-all "credential.$1.helper" 2> /dev/null | grep -q .
}

fzf_available() {
  command_available fzf
}

fish_available() {
  command_available fish
}

brew_available() {
  command_available brew
}

load_brew_shellenv() {
  if test -x /opt/homebrew/bin/brew; then
    brew=/opt/homebrew/bin/brew
  elif test -x /usr/local/bin/brew; then
    brew=/usr/local/bin/brew
  fi

  if test -n "${brew}"; then
    eval "$($brew shellenv)"
  fi
}

vscode_command() {
  if command_available code-insiders; then
    code="code-insiders"
  elif command_available code; then
    code="code"
  fi

  echo "$code"
}

find_targets() {
  local directory="$1"
  # only get the top level files/directories
  # also exclude the directory itself
  find "$directory" -mindepth 1 -maxdepth 1
}

# Top-level entries of home/ and config/ that link_directory_contents leaves
# alone, and the doctor's link checks with it. One list, so the two can't drift.
# Items managed by their own installer scripts (e.g. fish.sh handles config/fish,
# sshconfig.sh handles config/1password's role-aware agent.toml symlink).
# config/herdr is file-linked by symlinks.sh: herdr keeps live sockets,
# session.json, and logs in ~/.config/herdr, which must not land in the repo.
# config/herdr-app is file-linked the same way, for the same reason.
# config/herdr-core is file-linked likewise (templates only).
# config/ssh holds only authorized_keys.home, which sshconfig.sh reads in place
# (ADR 0054); nothing needs it under ~/.config.
# config/gost is file-linked by symlinks.sh (arm64 Macs only): ~/.config/gost is
# a real directory, and the one file in it is the relay's allowlist.
LINK_SKIP=(config home config/fish config/1password config/herdr config/herdr-app config/herdr-core config/ssh config/gost)

# link_skipped <relative path>: succeeds if the path is in LINK_SKIP.
link_skipped() {
  local s
  for s in "${LINK_SKIP[@]}"; do
    [[ "$1" = "$s" ]] && return 0
  done
  return 1
}

link_directory_contents() {
  local directory="$1"
  # A cloud session gets only what something there reads (ADR 0080): mise's
  # global config, and the ignore file home/.gitconfig.d/common points at.
  local cloud_links=" config/mise home/.gitignore "
  for linkable in $(find_targets "${directory}"); do
    if [ "${DOTPICKLES_ROLE:-}" = "claude-code-remote" ] && [[ "$cloud_links" != *" $linkable "* ]]; then
      continue
    fi
    if link_skipped "$linkable"; then
      continue
    fi

    if [ "$directory" = "home" ]; then
      target="$HOME/$(basename "$linkable")"
    elif [ "${directory}" = "config" ]; then
      target="$HOME/.config/$(basename "$linkable")"
    else
      echo "don't know where to put ${directory} links"
      return 1
    fi

    link "$linkable" "$target"
  done
}

# Ask a y/N question. Returns 0 for yes, 1 for no.
# In auto-yes mode, always returns 0. Scripts guard against
# non-interactive use at startup, so this always has a tty or --yes.
confirm() {
  local prompt="$1"
  if [ "${DOTPICKLES_YES:-}" = "1" ]; then
    return 0
  fi
  read -p "$prompt " -n 1 -r
  echo
  [[ $REPLY =~ ^[Yy]$ ]]
}

backup_path() {
  local target="$1"
  local timestamp
  timestamp="$(date +%Y%m%d-%H%M%S)"
  local backup="${target}.backup.${timestamp}"
  local counter=2
  while [ -e "$backup" ]; do
    backup="${target}.backup.${timestamp}-${counter}"
    counter=$((counter + 1))
  done
  echo "$backup"
}

# True when a path runs through a git worktree: Claude Code's (.claude/worktrees/)
# or a wt-managed one (.git/wt/). Links into one dangle once it is removed.
in_worktree_path() {
  case "$1" in
    */.claude/worktrees/* | */.git/wt/*) return 0 ;;
  esac
  return 1
}

# Wrong symlinks link() skipped, reprinted by report_skipped_links so they
# aren't lost in a long run. A script run on its own keeps them in this array and
# reports them from its own EXIT trap. A script that runs others (install.sh)
# calls start_skipped_links_summary: skips go to a shared file instead, which
# child scripts append to and only the top-level script prints, last.
SKIPPED_LINKS=()

# Make this process the one that prints the run's summary, unless an outer script already is.
start_skipped_links_summary() {
  [ -z "${DOTPICKLES_SKIPPED_FILE:-}" ] || return 0
  DOTPICKLES_SKIPPED_FILE="$(mktemp)"
  export DOTPICKLES_SKIPPED_FILE
  trap 'report_skipped_links; rm -f "$DOTPICKLES_SKIPPED_FILE"' EXIT
}

report_skipped_links() {
  local -a skipped_links=()
  local skipped
  if [ -n "${DOTPICKLES_SKIPPED_FILE:-}" ]; then
    if [ -s "$DOTPICKLES_SKIPPED_FILE" ]; then
      while IFS= read -r skipped; do
        skipped_links+=("$skipped")
      done < "$DOTPICKLES_SKIPPED_FILE"
      : > "$DOTPICKLES_SKIPPED_FILE"
    fi
  elif [ "${#SKIPPED_LINKS[@]}" -gt 0 ]; then
    skipped_links=("${SKIPPED_LINKS[@]}")
    SKIPPED_LINKS=()
  fi
  [ "${#skipped_links[@]}" -gt 0 ] || return 0
  echo
  echo "⚠️  ${#skipped_links[@]} wrong symlink(s) were skipped:"
  for skipped in "${skipped_links[@]}"; do
    echo "   $skipped"
  done
}

record_skipped_link() {
  if [ -n "${DOTPICKLES_SKIPPED_FILE:-}" ]; then
    # The top-level script prints it; don't report from here.
    echo "$1" >> "$DOTPICKLES_SKIPPED_FILE"
    return 0
  fi
  SKIPPED_LINKS+=("$1")
  # Report at exit, unless the script already has an EXIT trap of its own to call it from.
  [ -n "$(trap -p EXIT)" ] || trap report_skipped_links EXIT
}

link() {
  SKIPPED_LINKS+=("$1")
  # Report at exit, unless the script already has an EXIT trap of its own to call it from.
  [ -n "$(trap -p EXIT)" ] || trap report_skipped_links EXIT
}

link() {
  local linkable="$1"
  local target="$2"
  local display_target="${target/$HOME/~}"
  local source="${DIR}/${linkable}"

  if [ -L "$target" ]; then
    # Target is a symlink
    if [ "$(readlink "$target")" = "$source" ]; then
      echo "🔗 $display_target -> already linked"
    elif in_worktree_path "$(readlink "$target")" && ! in_worktree_path "$source"; then
      # Points into a worktree that will go away, even if it exists now.
      echo "🔗 $display_target -> was linked into a worktree ($(readlink "$target")), linking from $linkable"
      ln -sfn "$source" "$target"
    elif confirm "🔗 $display_target -> linked to $(readlink "$target"). Repoint to ${linkable}? [y/N]"; then
      echo "🔗 $display_target -> linking from $linkable"
      ln -sfn "$source" "$target"
    else
      echo "🔗 $display_target -> skipped (wrong symlink)"
      record_skipped_link "$display_target -> $(readlink "$target") (wanted $linkable)"
    fi
  elif [ -e "$target" ]; then
    # Target exists as real file or directory
    local filetype="file"
    [ -d "$target" ] && filetype="directory"

    if confirm "🔗 $display_target -> exists as $filetype. Replace with symlink to ${linkable}? [y/N]"; then
      local backup
      backup="$(backup_path "$target")"
      echo "🔗 $display_target -> backing up to ${backup##*/}"
      mv "$target" "$backup"
      echo "🔗 $display_target -> linking from $linkable"
      ln -s "$source" "$target"
    else
      echo "🔗 $display_target -> skipped ($filetype exists)"
    fi
  else
    # Target doesn't exist
    echo "🔗 $display_target -> linking from $linkable"
    ln -s "$source" "$target"
  fi
}

# Detect ~/Library/LaunchAgents symlinks that are dangling because their repo
# plist moved (e.g. a platform-gating move like LaunchAgents/foo.plist ->
# LaunchAgents/arm64-macos/foo.plist). Repoint them and force launchd to
# reload, since launchd runs an already-loaded job from memory and won't
# notice the plist moved until the next full re-scan (reboot). A plist that was
# deleted from the repo gets its job unloaded and its link removed.
repoint_dangling_launchagents() {
  local agents_dir="$HOME/Library/LaunchAgents"
  [ -d "$agents_dir" ] || return 0

  for target in "$agents_dir"/*.plist; do
    [ -e "$target" ] && continue # not dangling (valid symlink, real file, or no match)
    [ -L "$target" ] || continue # unmatched glob literal / not a symlink at all

    local name
    local current_repo_path=""
    name="$(basename "$target")"

    if running_arm64_macos && [ -d "$DIR/LaunchAgents/arm64-macos" ]; then
      current_repo_path="$(find "$DIR/LaunchAgents/arm64-macos" -maxdepth 1 -name "$name" -type f)"
    fi
    if [ -z "$current_repo_path" ]; then
      current_repo_path="$(find "$DIR/LaunchAgents" -maxdepth 1 -name "$name" -type f)"
    fi

    if [ -z "$current_repo_path" ] && running_home_role && [ -d "$DIR/LaunchAgents/home" ]; then
      current_repo_path="$(find "$DIR/LaunchAgents/home" -maxdepth 1 -name "$name" -type f)"
    fi

    if [ -z "$current_repo_path" ]; then
      case "$(readlink "$target")" in
        "$DIR"/LaunchAgents/* | "$(cd "$DIR" && pwd -P)"/LaunchAgents/* | "$HOME"/.pickles/LaunchAgents/*)
          echo "🧹 $name is gone from the repo, unloading it and removing the link"
          launchctl bootout "gui/$UID/${name%.plist}" 2> /dev/null || true
          rm "$target"
          ;;
        *)
          echo "⚠️  $target -> dangling, no applicable repo plist found (skipping)"
          ;;
      esac
      continue
    fi

    local relative="${current_repo_path#"$DIR"/}"
    echo "🔧 $target -> dangling, repo plist now at $relative"
    link "$relative" "$target"

    if [ "$(readlink "$target")" = "$current_repo_path" ]; then
      echo "🔄 reloading $name"
      launchctl unload "$target" 2> /dev/null || true
      launchctl load "$target" 2> /dev/null || true
    fi
  done
}

brew_bundle() {
  echo "🍻 running brew bundle"
  cat Brewfile "Brewfile.${DOTPICKLES_ROLE}" 2> /dev/null | brew bundle --file=- 2>&1 | sed 's/^/  → /'
  echo
}

vim_plugins() {
  echo "⌨️️ configuring vim"
  vim +PlugInstall +qall
  echo
}

# make sure op is logged in
op_ensure_signed_in() {
  if ! which op > /dev/null 2> /dev/null; then
    brew install 1password-cli
  fi

  if ! op whoami > /dev/null 2>&1; then
    op signin
  fi
}

# Detect and export DOTPICKLES_ROLE if it isn't already set. This is the single
# source of truth for the install/setup scripts: any script that sources
# functions.sh gets the role without re-implementing the hostname check, so a
# standalone run (e.g. ./gitconfig.sh) can't fall through to "Unexpected role".
# The interactive shells set it themselves (home/.zshenv,
# config/fish/conf.d/dotpickles-role.fish) because they can't source bash.
# Canonical names: home / work / work-coder / container / claude-code-remote.
# See ADR 0035, 0040, 0058.
# Precedence: claude-code-remote (cloud is also a container, so it must win) ->
# work-coder (a Coder workspace's devcontainer is also a container) ->
# container -> ~/.config/dotpickles-role -> work (name) -> home. The name is
# scutil's LocalHostName where scutil exists (macOS; /usr/sbin/scutil even when
# /usr/sbin isn't on PATH), never `hostname`: that falls
# back to reverse DNS there, and a stale router PTR record once made a home Mac
# "work". See doc/adr/0081.
dotpickles_detect_role() {
  if [ -n "${DOTPICKLES_ROLE:-}" ]; then
    return
  fi

  local file_role=""
  { read -r file_role < "$HOME/.config/dotpickles-role"; } 2> /dev/null || true
  case "$file_role" in
    home | work | work-coder | container | claude-code-remote) ;;
    *) file_role="" ;;
  esac

  if [ "${CLAUDE_CODE_REMOTE:-}" = "true" ]; then
    DOTPICKLES_ROLE=claude-code-remote
  elif [ "${CODER:-}" = "true" ]; then
    DOTPICKLES_ROLE=work-coder
  elif [ -f /.dockerenv ] || grep -q 'docker\|lxc\|containerd' /proc/1/cgroup 2> /dev/null || [ -n "${DOCKER_BUILD:-}" ]; then
    DOTPICKLES_ROLE=container
  elif [ -n "$file_role" ]; then
    DOTPICKLES_ROLE=$file_role
  else
    local detected_hostname
    if command -v scutil > /dev/null 2>&1; then
      detected_hostname=$(scutil --get LocalHostName 2> /dev/null || true)
    elif [ -x "${DOTPICKLES_SCUTIL:-/usr/sbin/scutil}" ]; then
      # A Mac whose PATH lacks /usr/sbin (LaunchAgents) still has scutil there.
      detected_hostname=$("${DOTPICKLES_SCUTIL:-/usr/sbin/scutil}" --get LocalHostName 2> /dev/null || true)
    else
      detected_hostname=$(hostnamectl hostname 2> /dev/null || hostname)
    fi
    if [[ "$detected_hostname" =~ ^josh-nichols- ]]; then
      DOTPICKLES_ROLE=work
    else
      DOTPICKLES_ROLE=home
    fi
  fi
  export DOTPICKLES_ROLE
}

# Run at source time so DOTPICKLES_ROLE is guaranteed set for every consumer.
dotpickles_detect_role

# Read a JSON or JSONC file to stdout, stripping comments and trailing commas.
# Shared by claudeconfig.sh, cloud-project-setup.sh, and local-project-setup.sh.
#
# Uses a single python3 parser rather than the node path it once had. The node
# path stripped comments with regexes that were not string-aware, so a glob like
# "~/Vaults/x/**/*.md" got its "/**/" eaten as an empty /* */ block comment,
# silently corrupting real permission values. python3 is present on both macOS
# and Ubuntu noble, and one string-aware implementation removes the whole class
# of "two parsers that disagree" bug. See scripts/test-read-json.sh.
read_json() {
  local file="$1"
  if ! command -v python3 > /dev/null 2>&1; then
    echo "read_json: python3 is required to parse $file" >&2
    return 1
  fi
  python3 - "$file" << 'PYEOF'
import json
import sys


def strip_comments(text):
    """Remove // and /* */ comments, but never inside string literals, so a
    URL like "http://x" or a glob like "a/**/b" survives untouched."""
    out = []
    i, n = 0, len(text)
    in_string = False
    while i < n:
        c = text[i]
        if in_string:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_string = False
            i += 1
            continue
        if c == '"':
            in_string = True
            out.append(c)
            i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            i += 2
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def strip_trailing_commas(text):
    """Remove a comma that is followed (after whitespace) by } or ]. Runs on
    already comment-free text, so a comment can never sit between the comma and
    the closing brace and hide it. Still string-aware, so a comma inside a
    string value is left alone."""
    out = []
    i, n = 0, len(text)
    in_string = False
    while i < n:
        c = text[i]
        if in_string:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_string = False
            i += 1
            continue
        if c == '"':
            in_string = True
            out.append(c)
            i += 1
            continue
        if c == ",":
            j = i + 1
            while j < n and text[j] in " \t\r\n":
                j += 1
            if j < n and text[j] in "}]":
                i += 1
                continue
            out.append(c)
            i += 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


file = sys.argv[1]
with open(file, "r") as f:
    content = f.read()

stripped = strip_trailing_commas(strip_comments(content))

try:
    data = json.loads(stripped)
except json.JSONDecodeError as e:
    sys.stderr.write("Error parsing " + file + ": " + str(e) + "\n")
    sys.exit(1)

print(json.dumps(data, separators=(",", ":")))
PYEOF
}
