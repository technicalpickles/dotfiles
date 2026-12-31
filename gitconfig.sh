#!/usr/bin/env bash

set -e

# shellcheck source=./functions.sh
source functions.sh

# In a cloud session ~/.gitconfig stays the image's own file, with our settings
# added. The platform refuses to read it through a symlink and logs "Failed to
# apply git identity" on every start (#213). When it can read the file, it sets
# user.name and user.email to Claude's after this runs, so ours come from
# includes, which git reads later. The image signs commits with the platform's
# key, which GitHub only verifies when the committer is noreply@anthropic.com,
# so Claude is the committer and we stay the author. See ADR 0080.
if [ "$DOTPICKLES_ROLE" = "claude-code-remote" ]; then
  echo "🔨 adding our settings to the cloud image's ~/.gitconfig"
  fragments="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/home/.gitconfig.d"
  if [ -L ~/.gitconfig ]; then rm ~/.gitconfig; fi
  git config --global committer.name Claude
  git config --global committer.email noreply@anthropic.com
  for fragment in common claude-agent-common home-identity; do
    git config --global --replace-all include.path "$fragments/$fragment" "/$fragment\$"
  done
  exit 0
fi

echo "🔨 rebuilding ~/.gitconfig.local"
rm -f ~/.gitconfig.local
rm -f ~/.gitconfig.d/1password

mkdir -p ~/.gitconfig.d

if [ -d ~/workspace ]; then
  echo "  → enabling maintenance for repositories"
  for git_dir in $HOME/workspace/*/.git; do
    repo_dir=$(dirname "$git_dir")
    git config --file ~/.gitconfig.local --add maintenance.repo "$repo_dir"
  done
fi

if command_available delta; then
  echo "  → enabling delta for pager"
  git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/delta
fi

if running_macos; then
  git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/macos
else
  # common sets core.fsmonitor = true for git's builtin daemon, which only
  # exists on macOS and Windows. On Linux every git command warns
  # "Empty last update token" instead. ~/.gitconfig.local is included after
  # common, so this wins.
  git config --file ~/.gitconfig.local core.fsmonitor false
fi

# Automic Vault's GPG Signing Gate is the preferred signing backend when the app
# is installed: no 1Password, approval/push-notification gating per launcher.
# ~/.gitconfig.signing.local is generated (not tracked) so the claude-agent-*
# configs can include it too; when AV is absent it isn't written and git
# silently skips the include, leaving the SSH signing below in effect.
# See home/.gitconfig.d/av-signing.
rm -f ~/.gitconfig.signing.local
av_signing=false
if running_macos && [ -x "/Applications/Automic Vault.app/Contents/MacOS/av-gpg" ]; then
  echo "  → enabling Automic Vault gpg signing"
  av_signing=true
  git config --file ~/.gitconfig.signing.local --add include.path ~/.gitconfig.d/av-signing
fi

signing=false
case "$DOTPICKLES_ROLE" in
  home | container | coi-host)
    # home is the personal-machine identity. container and coi-host reuse it as a
    # basic identity; the 1Password signing block below is macOS-only so it's a
    # no-op on Linux containers / the COI incus host VM.
    echo "  → using home identity for git"
    git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/home-identity

    if [ "$av_signing" = true ]; then
      : # signing handled by Automic Vault (above)
    elif running_macos && test -d '/Applications/1Password.app/'; then
      echo "  → enabling 1password ssh key signing"
      signing=true

      op_ensure_signed_in

      git config --file ~/.gitconfig.local gpg.ssh.program "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
      signing_key=$(op item list --tags 'ssh signing','home' --format=json | op item get - --fields 'public key')
      if [[ -n "$signing_key" ]]; then
        git config --file ~/.gitconfig.local user.signingkey "$signing_key"
      else
        echo "uh oh, couldn't find an SSH key in 1password to use" >&2
        exit 1
      fi
    fi
    ;;
  work)
    echo " → using work identify for git"
    git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/work-identity

    if [ "$av_signing" != true ]; then
      echo "  → enabling work ssh key signing"
      signing=true

      if [ -f "$HOME/.ssh/id_ed25519.pub" ]; then
        git config --file ~/.gitconfig.local user.signingkey "$HOME/.ssh/id_ed25519.pub"
      fi
    fi
    ;;
  work-coder)
    # Key is provisioned and registered on GitHub by the Coder template. See ADR 0058.
    echo " → using work identity for git (Coder workspace)"
    git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/work-identity

    coder_signing_key="$HOME/.ssh/git-commit-signing/coder"
    if [ -f "$coder_signing_key" ]; then
      echo "  → enabling Coder ssh key signing"
      signing=true
      git config --file ~/.gitconfig.local user.signingkey "$coder_signing_key"
    else
      echo "  ⚠ $coder_signing_key not found, leaving commit signing off" >&2
    fi
    ;;
  *)
    echo "Unexpected role: $DOTPICKLES_ROLE"
    exit 1
    ;;
esac

if [ "$av_signing" = true ]; then
  git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.signing.local
elif [ "$signing" = true ]; then
  git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/signing
fi

# av-gpg only signs; `git log --show-signature` / %G? verification goes to plain
# gpg, which needs the signer's public key and some trust in it or every
# AV-signed commit shows E (no key) or U (untrusted). GitHub already serves the
# public keys on the account, so import those and mark them ultimately trusted
# (it's my own account). Best effort: needs gpg, network, and a writable
# ~/.gnupg (the Claude Code sandbox blocks it), and a miss only costs local
# verification, not signing.
if [ "$av_signing" = true ]; then
  gpg_keys_url="https://github.com/technicalpickles.gpg"
  if command_available gpg; then
    gpg_keys=$(mktemp)
    if curl -fsS --max-time 15 "$gpg_keys_url" -o "$gpg_keys" 2> /dev/null && [ -s "$gpg_keys" ]; then
      if gpg --batch --quiet --import "$gpg_keys" 2> /dev/null; then
        # primary key fingerprints are the first fpr: line after each pub: line
        gpg --batch --show-keys --with-colons "$gpg_keys" 2> /dev/null \
          | awk -F: '/^pub:/ {want=1; next} /^fpr:/ && want {print $10 ":6:"; want=0}' \
          | gpg --batch --import-ownertrust 2> /dev/null \
          && echo "  → imported GitHub gpg keys for local commit verification"
      else
        echo "  → could not write ~/.gnupg; skipping gpg key import (git log will show E/U for AV-signed commits)"
      fi
    else
      echo "  → could not fetch $gpg_keys_url; skipping gpg key import"
    fi
    rm -f "$gpg_keys"

    # GitHub's own commit-signing key (squash merges, web UI commits) so those
    # show G too. Unlike the account keys above this is someone else's key, so
    # pin the fingerprint and require two independent GitHub endpoints to agree
    # (the .gpg download and the REST API's key list) before trusting it. If
    # either misses the pin, nothing is imported or trusted and the message says
    # which one, so a rotation (update github_fpr after checking
    # https://github.com/web-flow.gpg) reads differently from an outage.
    github_fpr="968479A1AFF927E37D1A566BB5690EEEBB952194"
    github_keys=$(mktemp)
    github_file_ok=false
    github_api_ok=false
    if curl -fsS --max-time 15 https://github.com/web-flow.gpg -o "$github_keys" 2> /dev/null; then
      gpg --batch --show-keys --with-colons "$github_keys" 2> /dev/null | grep -q "^fpr:::::::::$github_fpr:" \
        && github_file_ok=true
    fi
    # the API reports the key's long ID (last 16 hex of the fingerprint)
    if curl -fsS --max-time 15 https://api.github.com/users/web-flow/gpg_keys 2> /dev/null | grep -q "\"key_id\": *\"${github_fpr: -16}\""; then
      github_api_ok=true
    fi
    if $github_file_ok && $github_api_ok; then
      gpg --batch --quiet --import "$github_keys" 2> /dev/null \
        && echo "$github_fpr:6:" | gpg --batch --import-ownertrust 2> /dev/null \
        && echo "  → imported GitHub's commit-signing key (pinned, confirmed by web and API)"
    else
      echo "  → skipping GitHub's commit-signing key: pinned fingerprint not confirmed (web: $github_file_ok, api: $github_api_ok)"
    fi
    rm -f "$github_keys"
  fi
fi

if fzf_available; then
  echo "  → enabling fzf specific settings"

  git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/fzf
fi

if command_available git-duet; then
  echo "  → enabling git-duet specific settings"
  git config --file ~/.gitconfig.local --add include.path ~/.gitconfig.d/duet
fi

if command_available gh; then
  # This must run LAST. /opt/homebrew/etc/gitconfig (Homebrew's system-level
  # config, always read before ~/.gitconfig and everything it includes) sets a
  # bare, unscoped `credential.helper = osxkeychain`. Git tries helpers for a
  # URL in file-read order, so that system-level entry is always first in line
  # -- no ordering earlier in this script can put gh ahead of it. The empty
  # `--replace-all ... ""` is git's documented reset: it clears every
  # credential.helper entry accumulated so far for that URL (system-level
  # osxkeychain included), so the `!gh auth git-credential` added right after
  # it is the *only* helper left for github.com/gist.github.com. Without this,
  # osxkeychain silently answers `git credential fill` first, bypassing gh's
  # hardened Secret Gate entirely (confirmed via GIT_TRACE=1: only
  # `git-credential-osxkeychain get` ran, gh was never invoked) -- and each
  # successful auth re-caches a credential in osxkeychain via `store`, which
  # is what makes the leak self-healing/recurring even after manually
  # deleting the stale Keychain item.
  #
  # Skipped per URL when the system config already has its own helper there
  # (see system_owns_credentials_for): on a Coder workspace the reset would
  # throw away /etc/gitconfig's `helper = coder` and route git through gh
  # for no reason.
  gh_path=$(which gh)
  for remote in https://github.com https://gist.github.com; do
    if system_owns_credentials_for "$remote"; then
      echo "  → leaving $remote credentials to the system gitconfig's helper"
      continue
    fi
    echo "  → enabling gh credential helper for $remote (reset, so it wins over osxkeychain)"
    git config --file ~/.gitconfig.local --replace-all "credential.$remote.helper" ""
    git config --file ~/.gitconfig.local --add "credential.$remote.helper" "!$gh_path auth git-credential"
  done
fi
