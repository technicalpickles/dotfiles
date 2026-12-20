#!/usr/bin/env bash

set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$DIR/functions.sh"

CONFIG_FILE="$DIR/config/mise/config.toml"

# Create config.toml if it doesn't exist
if [[ ! -f "$CONFIG_FILE" ]]; then
  echo "📦 Creating mise config.toml..."
  cat > "$CONFIG_FILE" << 'EOF'
# This file is gitignored - it contains machine-specific tool versions.
#
# Versioned configuration lives in conf.d/ and installs everywhere:
#   - path.toml:     PATH additions (~/.cargo/bin, etc.)
#   - dotfiles.toml: shared tools (fnox, go, hk, pkl, node, python, uv, etc.)
#
# Add machine-specific overrides or extras below. Example:
#
#   [tools]
#   ruby = "3.4"
#   bun = "latest"

[tools]

[settings]
EOF
  echo "✅ Created $CONFIG_FILE"
  echo "   Edit it to add your language runtimes."
else
  echo "📦 mise config.toml already exists"
fi

# Role-gated tool files live in config/mise/<set>/ and get linked into conf.d/
# (gitignored) so mise picks them up. Where a set doesn't apply, drop a stale
# link left over from a role change.
#   home/        home role only
#   not-remote/  every role except claude-code-remote (no statusline in the cloud)
#   macos/       macOS only (the 1Password app, and so `op`, lives there)
link_tool_set() {
  local set_name="$1" applies="$2" tool_file link_path
  for tool_file in "$DIR"/config/mise/"$set_name"/*.toml; do
    [ -f "$tool_file" ] || continue
    link_path="$DIR/config/mise/conf.d/$(basename "$tool_file")"
    if "$applies"; then
      echo "📦 linking $set_name mise tools: $(basename "$tool_file")"
      ln -sfn "../$set_name/$(basename "$tool_file")" "$link_path"
    elif [ -L "$link_path" ]; then
      echo "📦 removing $set_name mise tools link: $(basename "$tool_file")"
      rm "$link_path"
    fi
  done
}

link_tool_set home running_home_role
running_not_remote_role() {
  [ "${DOTPICKLES_ROLE:-home}" != "claude-code-remote" ]
}

link_tool_set not-remote running_not_remote_role
link_tool_set macos running_macos
