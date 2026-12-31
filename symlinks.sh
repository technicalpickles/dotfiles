#!/usr/bin/env bash

set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DIR

# Parse flags
for arg in "$@"; do
  case "$arg" in
    --yes | -y) export DOTPICKLES_YES=1 ;;
  esac
done

if [[ -f .env ]]; then
  source .env
fi

# shellcheck source=./functions.sh
source ./functions.sh

# Guard: non-interactive without --yes is an error
if [ "${DOTPICKLES_YES:-}" != "1" ] && [ ! -t 0 ]; then
  echo "Error: not running interactively. Use --yes/-y for unattended mode." >&2
  exit 1
fi

link_directory_contents home

mkdir -p "$HOME/.config"
link_directory_contents config

# herdr: link only config.toml, not the directory. herdr keeps live unix
# sockets, session.json, and logs alongside it in ~/.config/herdr; a directory
# symlink would put that runtime state in the repo, where `git clean -xfd`
# would eat the live session.
mkdir -p "$HOME/.config/herdr"
link config/herdr/config.toml "$HOME/.config/herdr/config.toml"

# herdr-app (the desktop app): same file-level rule. ~/.config/herdr-app holds
# its live socket, telemetry, view/window state, and app-rewritten files
# (AGENTS.md, frame/, icons/). settings.json stays unlinked: the app writes it
# from the Settings UI, and a write that renames over a symlink would silently
# swap it for a plain file. config/herdr-app/settings.json is the seed, copied
# only when none exists.
mkdir -p "$HOME/.config/herdr-app/themes"
link config/herdr-app/keys.json "$HOME/.config/herdr-app/keys.json"
for theme in config/herdr-app/themes/*.json; do
  link "$theme" "$HOME/.config/herdr-app/themes/$(basename "$theme")"
done
# Layouts: only the ones we own. The shipped ones (main, terminals, win98) are
# rewritten by the app on update. main-copy is a fork of main that swaps in
# pickleton mods from the pickleton repo (herdr/app-mods/install links those).
mkdir -p "$HOME/.config/herdr-app/layouts"
for layout in config/herdr-app/layouts/*.json; do
  link "$layout" "$HOME/.config/herdr-app/layouts/$(basename "$layout")"
done
# Mods we own (config/herdr-app/mods/<name>), one symlink each: shipped mods
# share ~/.config/herdr-app/mods and the app rewrites them on update.
mkdir -p "$HOME/.config/herdr-app/mods"
for mod in config/herdr-app/mods/*/; do
  link "${mod%/}" "$HOME/.config/herdr-app/mods/$(basename "$mod")"
done
# Seed the theme without owning settings.json: only when none is set, so a
# later pick from the app's theme menu sticks.
herdr_app_settings="$HOME/.config/herdr-app/settings.json"
if [ ! -s "$herdr_app_settings" ]; then
  cp config/herdr-app/settings.json "$herdr_app_settings"
fi
if command -v jq > /dev/null; then
  if [ ! -s "$herdr_app_settings" ]; then
    echo '{"theme": "catppuccin"}' > "$herdr_app_settings"
  elif [ "$(jq -r '.theme // empty' "$herdr_app_settings")" = "" ]; then
    jq '.theme = "catppuccin"' "$herdr_app_settings" > "$herdr_app_settings.tmp" \
      && mv "$herdr_app_settings.tmp" "$herdr_app_settings"
  fi
fi

# herdr-core (hc): link only the templates; the dir also holds live state.
mkdir -p "$HOME/.config/herdr-core/templates"
for tpl in config/herdr-core/templates/*.md; do
  link "$tpl" "$HOME/.config/herdr-core/templates/$(basename "$tpl")"
done

# Link LaunchAgents if on macOS
if running_macos; then
  mkdir -p "$HOME/Library/LaunchAgents"
  repoint_dangling_launchagents
  echo "🚀 linking LaunchAgents"
  for agent in LaunchAgents/*.plist; do
    if [ -f "$agent" ]; then
      target="$HOME/Library/LaunchAgents/$(basename "$agent")"
      link "$agent" "$target"
    fi
  done
fi

# Link arm64-only LaunchAgents (e.g. agents that hard-code /opt/homebrew)
if running_arm64_macos; then
  # gost: link only the allowlist the relay LaunchAgent reads, as with herdr.
  mkdir -p "$HOME/.config/gost"
  link config/gost/agent-ssh-relay.yml "$HOME/.config/gost/agent-ssh-relay.yml"

  echo "🚀 linking arm64-macos LaunchAgents"
  for agent in LaunchAgents/arm64-macos/*.plist; do
    if [ -f "$agent" ]; then
      target="$HOME/Library/LaunchAgents/$(basename "$agent")"
      link "$agent" "$target"
    fi
  done
fi

# Link home-role-only LaunchAgents (e.g. personal-account sync jobs)
if running_macos && running_home_role; then
  echo "🚀 linking home-role LaunchAgents"
  for agent in LaunchAgents/home/*.plist; do
    if [ -f "$agent" ]; then
      target="$HOME/Library/LaunchAgents/$(basename "$agent")"
      link "$agent" "$target"
    fi
  done
fi
