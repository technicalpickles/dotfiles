#!/usr/bin/env bash

set -eo pipefail

# Parse flags
while [ $# -gt 0 ]; do
  case "$1" in
    --yes | -y) export DOTPICKLES_YES=1 ;;
    # Cloud setup commands can't count on the env var detection reads, so take it as a flag.
    --role)
      export DOTPICKLES_ROLE="${2:?--role needs a value}"
      ROLE_FLAG="$DOTPICKLES_ROLE"
      shift
      ;;
    --role=*)
      export DOTPICKLES_ROLE="${1#--role=}"
      ROLE_FLAG="$DOTPICKLES_ROLE"
      ;;
  esac
  shift
done

# Automated container builds (DOCKER_BUILD, same signal functions.sh uses to
# detect the "container" role) imply --yes: there's no tty to prompt on, and
# no human around to answer confirm()'s y/N questions in functions.sh.
if [ -n "${DOCKER_BUILD:-}" ]; then
  export DOTPICKLES_YES=1
fi

# `coder dotfiles` runs install.sh with no tty and no way to pass flags.
if [ "${CODER:-}" = "true" ] && [ ! -t 0 ]; then
  export DOTPICKLES_YES=1
fi

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DIR

# Ensure ~/.pickles points to this repo, even if cloned elsewhere (e.g. devcontainers)
if [[ "$DIR" != "$HOME/.pickles" ]] && [[ ! -e "$HOME/.pickles" ]]; then
  ln -s "$DIR" "$HOME/.pickles"
  echo "🔗 Symlinked ~/.pickles -> $DIR"
fi

if [[ -f .env ]]; then
  source .env
fi

# shellcheck source=./functions.sh
# Sourcing functions.sh detects and exports DOTPICKLES_ROLE if unset (respecting
# any value from the environment or .env above). See functions.sh / ADR 0035.
source ./functions.sh
echo "role: $DOTPICKLES_ROLE"

# --role home|work is an explicit choice, so remember it: the shells read this
# file ahead of the hostname check (ADR 0081). Any other value, or no --role,
# leaves the file alone.
case "${ROLE_FLAG:-}" in
  home | work)
    mkdir -p "$HOME/.config"
    echo "$ROLE_FLAG" > "$HOME/.config/dotpickles-role"
    ;;
esac

# Child scripts add their skipped links to one file; print them all last, even if one fails.
start_skipped_links_summary

# Guard: non-interactive without --yes is an error
if [ "${DOTPICKLES_YES:-}" != "1" ] && [ ! -t 0 ]; then
  echo "Error: not running interactively. Use --yes/-y for unattended mode." >&2
  exit 1
fi

if running_macos; then
  # Prevent sleeping during script execution, as long as the machine is on AC power
  caffeinate -s -w $$ &
fi

if running_macos; then
  load_brew_shellenv

  if ! brew_available; then
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    load_brew_shellenv
  fi

  brew_bundle
fi

# The only submodule is a vim plugin, which a cloud session doesn't use.
if [ "$DOTPICKLES_ROLE" != "claude-code-remote" ]; then
  git submodule init
  git submodule update
fi

link_directory_contents home

mkdir -p "$HOME/.config"
./miseconfig.sh
link_directory_contents config

# claude-code-remote: no brew, and mise isn't in the image. Install it from the GitHub
# release (MISE_VERSION skips the installer's index lookup on mise.jdx.dev; the installer
# checks the archive's SHA-256), then the global tools. Repo-local tools (skift's sqlc, ...)
# are `mise install` in that repo.
if [ "$DOTPICKLES_ROLE" = "claude-code-remote" ]; then
  export PATH="$HOME/.local/bin:$PATH"
  if ! command_available mise; then
    echo "🧰 installing mise"
    mise_installer="$(mktemp)"
    if curl -fsSL https://mise.run -o "$mise_installer"; then
      # renovate: datasource=github-releases depName=jdx/mise
      MISE_VERSION=v2026.12.15 MISE_INSTALL_FROM_GITHUB=1 sh "$mise_installer" || echo "  ⚠ mise install failed" >&2
    else
      echo "  ⚠ could not download the mise installer" >&2
    fi
    rm -f "$mise_installer"
  fi
  if command_available mise; then
    # From $HOME, so this repo's own mise.toml doesn't shadow the global config.
    mise --cd "$HOME" install || echo "  ⚠ some mise tools failed to install" >&2
  else
    echo "  ⚠ mise not found, skipping tool install" >&2
  fi
fi

# No brew on Coder; fish/herdr/yq/worktrunk go in global config.toml since conf.d/ also applies on macOS.
# No gh here: a mise shim would shadow the template's authenticated /usr/local/bin/gh.
# git-lfs only when missing: a mise shim ahead of the template's makes `git clone` fail on the repo's untrusted mise.toml.
if [ "$DOTPICKLES_ROLE" = "work-coder" ]; then
  export PATH="$HOME/.local/bin:$PATH"
  if command_available mise; then
    echo "🧰 installing tools with mise"
    mise_tools="github:fish-shell/fish-shell herdr yq worktrunk github:hmans/beans github:dolthub/dolt neovim"
    command_available git-lfs || mise_tools="$mise_tools git-lfs"
    # shellcheck disable=SC2086
    mise use --global $mise_tools || echo "  ⚠ mise use failed" >&2
    # From $HOME, so this repo's own mise.toml (node 22) doesn't shadow the global node lts.
    mise --cd "$HOME" install || echo "  ⚠ some mise tools failed to install" >&2
    eval "$(mise activate bash --shims)"
  else
    echo "  ⚠ mise not found, skipping tool install" >&2
  fi

  # Only symlinks.sh links this, and install.sh doesn't run it; link_directory_contents skips config/herdr.
  mkdir -p "$HOME/.config/herdr"
  link config/herdr/config.toml "$HOME/.config/herdr/config.toml"

  # nvim config is its own repo (ADR 0022); clone and symlink it by hand since there's no brew here.
  if [ ! -d "$HOME/workspace/pickled-lazyvim" ]; then
    git clone https://github.com/technicalpickles/pickled-lazyvim.git "$HOME/workspace/pickled-lazyvim" || echo "  ⚠ pickled-lazyvim clone failed" >&2
  fi
  [ -d "$HOME/workspace/pickled-lazyvim" ] && ln -sfn "$HOME/workspace/pickled-lazyvim" "$HOME/.config/nvim"
fi

echo

./gitconfig.sh
# Cloud sessions have no SSH and no taskwarrior.
if [ "$DOTPICKLES_ROLE" != "claude-code-remote" ]; then
  ./sshconfig.sh
  ./taskrc.sh
fi

if running_macos; then
  ./karabinerconfig.sh

  echo "🍎 configuring macOS defaults"
  ~/.macos
  echo

  echo "🔐 configuring SSH to use keychain"
  ssh-add --apple-load-keychain

  # ./gh-shorthand.sh
fi

# Runs after gitconfig.sh/sshconfig.sh (agent git identity fragments and the
# 1Password SSH agent allowlist need to already be in place) and after the
# macOS keychain ssh-add above (so a live SSH key check has keys to find).
# Guarded because claudeconfig.sh hard-exits without claude/jq, and this repo
# installs on machines that have neither (e.g. a fresh coi-host VM before
# Claude Code is installed). SKIP_SSH_CHECK is read directly from the
# environment by claudeconfig.sh, so SKIP_SSH_CHECK=1 ./install.sh reaches it
# without any extra plumbing here.
if command_available claude && command_available jq; then
  echo "🤖 configuring Claude Code"
  ./claudeconfig.sh
else
  missing=()
  command_available claude || missing+=(claude)
  command_available jq || missing+=(jq)
  echo "⏭  skipping claudeconfig.sh (missing: ${missing[*]})"
  echo "   run later with: DOTPICKLES_ROLE=$DOTPICKLES_ROLE ./claudeconfig.sh"
fi

echo

if ! running_codespaces; then
  #  ./vim.sh
  # No one types at a cloud session, so it skips the terminal setup.
  if [ "$DOTPICKLES_ROLE" != "claude-code-remote" ]; then
    ./tmux.sh
    ./fish.sh
    ./bash.sh
  fi
  ./skills.sh
  if [ "$DOTPICKLES_ROLE" != "claude-code-remote" ]; then
    ./herdr.sh
    ./prime.sh
  fi
fi

echo "✅ Done"
