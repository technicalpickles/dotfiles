#!/usr/bin/env bash
# Run the ccr-sim image with this repo mounted where a cloud session clones it.
#
#   scripts/ccr-sim/run.sh                 interactive shell, CLAUDE_CODE_REMOTE=true
#   CCR_SETUP_TIME=1 scripts/ccr-sim/run.sh   same, but CLAUDE_CODE_REMOTE unset,
#                                           approximating when the setup script runs
#   scripts/ccr-sim/run.sh ./dotfiles/claudeconfig.sh   run one command and exit
#
# The repo is copied into the container (not bind-mounted writable) so symlinks
# claudeconfig.sh creates into the clone can't touch your working tree; edit on
# the host and re-run to pick up changes. Set CCR_MOUNT=rw to mount it directly.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENGINE="${CONTAINER_ENGINE:-$(command -v docker || command -v podman)}"

args=(run --rm -it -w /home/user)
if [ "${CCR_MOUNT:-ro}" = rw ]; then
  args+=(-v "$REPO:/home/user/dotfiles")
else
  args+=(-v "$REPO:/mnt/dotfiles:ro")
fi
if [ -n "${CCR_SETUP_TIME:-}" ]; then
  args+=(-e CLAUDE_CODE_REMOTE= )
fi

if [ "${CCR_MOUNT:-ro}" = rw ]; then
  exec "$ENGINE" "${args[@]}" ccr-sim "${@:-bash}"
fi

# Copy-in mode: seed /home/user/dotfiles from the read-only mount, then run.
exec "$ENGINE" "${args[@]}" ccr-sim bash -c '
  cp -a /mnt/dotfiles /home/user/dotfiles
  if [ "$#" -gt 0 ]; then exec "$@"; else exec bash; fi
' _ "$@"
