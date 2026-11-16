#!/usr/bin/env bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/functions.sh"

# Prerequisite checks
if ! command_available claude; then
  echo "Error: claude command not found. Install Claude Code first."
  exit 1
fi

if ! command_available jq; then
  echo "Error: jq required for JSON merging. Install with: brew install jq"
  exit 1
fi

use_real_binaries jq python3

# Node strips TypeScript types natively from 22.18, which claude/generate-settings.mts relies on.
if ! command_available node || ! node -e 'const [major, minor] = process.versions.node.split(".").map(Number); process.exit(major > 22 || (major === 22 && minor >= 18) ? 0 : 1)'; then
  echo "Error: node >= 22.18 required to generate settings.json. Install with: mise install node"
  exit 1
fi

# Args. CHECK_SSH (flag or env) adds the agent SSH key validation after apply. It is opt-in
# because it makes live GitHub/SSH/SSO calls (~15s) and fails on a fresh machine whose key
# isn't registered or SSO-authorized yet.
CHECK_SSH="${CHECK_SSH:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --check-ssh)
      CHECK_SSH=1
      shift
      ;;
    -h | --help)
      echo "Usage: claudeconfig.sh [--check-ssh]"
      echo
      echo "Applies Claude config for \$DOTPICKLES_ROLE (settings.json, marketplaces,"
      echo "symlinks, MCP servers)."
      echo
      echo "  --check-ssh  also validate the role's agent SSH key (fail-loud, live network"
      echo "               checks, ~15s). Also: CHECK_SSH=1."
      exit 0
      ;;
    *)
      echo "Error: unknown argument: $1" >&2
      echo "Run 'claudeconfig.sh --help' for usage." >&2
      exit 2
      ;;
  esac
done

# read_json (JSONC parser) now lives in functions.sh, shared with
# cloud-project-setup.sh and local-project-setup.sh.

# Detect role (uses existing DOTPICKLES_ROLE from environment)
ROLE="${DOTPICKLES_ROLE:-home}"
echo "Configuring Claude Code for role: $ROLE"

# Ensure ~/.claude exists and symlink managed files
setup_claude_directory() {
  echo "Setting up ~/.claude directory..."

  mkdir -p "$HOME/.claude"
  mkdir -p "$HOME/.claude/skills"

  # Symlink CLAUDE.md (user's global instructions)
  local claude_md="$DIR/claude/CLAUDE.md"
  local claude_md_target="$HOME/.claude/CLAUDE.md"
  if [ -L "$claude_md_target" ]; then
    echo "  ✓ CLAUDE.md already symlinked"
  elif [ -f "$claude_md_target" ]; then
    echo "  ⚠ CLAUDE.md exists as regular file, skipping (remove manually to symlink)"
  else
    ln -s "$claude_md" "$claude_md_target"
    echo "  ✓ CLAUDE.md symlinked"
  fi

  # Symlink ccline (statusline) config -- only config.toml/models.toml are
  # user-managed; the binary and stock themes/ stay unmanaged in ~/.claude/ccline.
  mkdir -p "$HOME/.claude/ccline"
  link "claude/ccline/config.toml" "$HOME/.claude/ccline/config.toml"
  link "claude/ccline/models.toml" "$HOME/.claude/ccline/models.toml"

  # pstack model overrides (loaded via the @ include in claude/CLAUDE.md; pstack
  # reads its session hook setting from the same path).
  link "claude/pstack-models.md" "$HOME/.claude/pstack-models.md"

  # Symlink rules/ (topic-specific global agent instructions, loaded like CLAUDE.md).
  # Per-file, not a single directory symlink, so a rule can opt out of roles it
  # doesn't apply to via a `<!-- dotpickles_role: role1,role2 -->` marker on its
  # first line (absent marker = every role). See "Role-Scoping a Rule" in
  # .claude/rules/claude-config.md.
  link_rules

  # Nest pickletown's project rules inside ours. Claude walks the user rules dir
  # recursively and follows symlinks, so this makes pt conventions (beans,
  # sandbox EPERM retries, qmd, mise) load in every session -- not just ones whose
  # cwd sits under ~/pickleton, which is all the project-scoped walk covers. Same
  # reasoning as the global pickletown session hooks in claude/roles/work.jsonc.
  # Symlinked directly into ~/.claude/rules now that it's a real directory (not
  # a whole-dir symlink), so no gitignore entry is needed for it in this repo.
  local pt_rules="$HOME/pickleton/.claude/rules"
  local pt_rules_link="$HOME/.claude/rules/pickletown"
  if [ ! -d "$pt_rules" ]; then
    echo "  - pickletown rules not found, skipping"
  elif [ -L "$pt_rules_link" ] && [ "$(readlink "$pt_rules_link")" = "$pt_rules" ]; then
    echo "  ✓ pickletown rules already nested"
  elif [ -e "$pt_rules_link" ] || [ -L "$pt_rules_link" ]; then
    echo "  ⚠ ~/.claude/rules/pickletown points elsewhere, leaving alone"
  else
    ln -s "$pt_rules" "$pt_rules_link"
    echo "  ✓ pickletown rules nested at ~/.claude/rules/pickletown"
  fi
}

# Symlink claude/rules/*.md into ~/.claude/rules/ individually (not as one
# directory symlink), so each file can be scoped to specific DOTPICKLES_ROLE
# values via a `<!-- dotpickles_role: role1,role2 -->` marker on its first
# line. A file with no marker links for every role, same as before this
# existed. Re-running removes a role-scoped file's link if the marker no
# longer matches $ROLE (e.g. role changed on this machine).
link_rules() {
  local rules_source="$DIR/claude/rules"
  local rules_target="$HOME/.claude/rules"

  if [ -L "$rules_target" ]; then
    if [ "$(readlink "$rules_target")" = "$rules_source" ]; then
      echo "  🔁 ~/.claude/rules: migrating from whole-dir symlink to per-file (role scoping)"
      rm "$rules_target"
      mkdir -p "$rules_target"
    else
      echo "  ⚠ ~/.claude/rules is a symlink to something else, leaving alone"
      return
    fi
  else
    mkdir -p "$rules_target"
  fi

  local file name role_tag
  for file in "$rules_source"/*.md; do
    [ -f "$file" ] || continue
    name="$(basename "$file")"
    role_tag="$(head -n1 "$file" | sed -n 's/^<!-- *dotpickles_role: *\([^ ]*\) *-->.*$/\1/p')"

    if [ -z "$role_tag" ] || [[ ",$role_tag," == *",$ROLE,"* ]]; then
      link "claude/rules/$name" "$rules_target/$name"
    elif [ -L "$rules_target/$name" ] && [ "$(readlink "$rules_target/$name")" = "$file" ]; then
      echo "  - $name -> unlinked (role '$ROLE' not in: $role_tag)"
      rm "$rules_target/$name"
    fi
  done
}

setup_claude_directory

# Pre-create sandbox cache directories that tools can't create themselves.
# Sandbox allowWrite permits writes UNDER an allowed path, but creating the
# directory itself requires write access to its parent, which isn't allowed.
# Without this, pip emits "cache disabled" and falls back to no-cache mode.
setup_sandbox_dirs() {
  echo "Pre-creating sandbox cache directories..."
  local pip_cache
  if [ "$(uname)" = "Darwin" ]; then
    pip_cache="$HOME/Library/Caches/pip"
  else
    pip_cache="${XDG_CACHE_HOME:-$HOME/.cache}/pip"
  fi
  mkdir -p "$pip_cache"
  echo "  ✓ $pip_cache"
  # plannotator writes ~/.plannotator/sessions/<pid>.json; allowWrite covers
  # writes under ~/.plannotator but not creating the dir itself (needs ~/).
  mkdir -p "$HOME/.plannotator"
  echo "  ✓ ~/.plannotator"
}

setup_sandbox_dirs

# Merge claude/roles + claude/stacks (+ the private overlay) into ~/.claude/settings.json.
# Run from $DIR so mise picks the repo's pinned node.
generate_settings() {
  (cd "$DIR" && node claude/generate-settings.mts)
}

generate_settings

# herdr resumes Claude panes after a server restart (host shutdown, Coder
# workspace stop) only if its Claude integration reported each pane's session
# ID. The integration writes ~/.claude/hooks/herdr-agent-state.sh and merges a
# SessionStart entry into settings.json -- which generate_settings just
# replaced -- so it has to be (re)installed after every regeneration. Letting
# herdr write its own entry keeps the versioned hook script and its matcher in
# sync with the installed herdr. The hook exits early outside herdr panes, so
# it's safe for every role.
install_herdr_claude_integration() {
  if ! command_available herdr; then
    return
  fi

  echo "Installing herdr Claude integration..."
  if herdr integration install claude > /dev/null; then
    echo "  ✓ herdr session hook installed"
  else
    echo "  ✗ herdr integration install failed (continuing anyway)" >&2
  fi
}

install_herdr_claude_integration

# Configure marketplaces (non-interactive). Lives in its own script so it can
# run without the rest of this file (see claude/configure-marketplaces.sh).
DOTPICKLES_ROLE="$ROLE" "$DIR/claude/configure-marketplaces.sh"

# Register MCP servers into ~/.claude.json (user scope) from the shared
# manifest. Claude owns ~/.claude.json's format, so we drive the `claude mcp`
# CLI rather than hand-editing the file. Add-if-missing (idempotent), matching
# configure_marketplaces, but a registered server whose url (or command + args)
# drifted from the manifest is removed and re-added, after its replacement
# passes validation, so a bad manifest entry never deletes a working one. To change only headers or
# the transport, remove it first (`claude mcp remove <name> -s user`) and re-run.
configure_mcp_servers() {
  echo "Configuring MCP servers..."

  local manifest="$DIR/claude/mcp-servers.jsonc"
  if [ ! -f "$manifest" ]; then
    echo "Error: $manifest not found"
    exit 1
  fi

  local servers_json
  servers_json=$(read_json "$manifest" | jq -c '.servers // {}')

  # The private overlay (see the settings merge above) may add servers under
  # "mcpServers", same entry shape as the manifest plus optional "headers".
  # That is where servers naming internal hosts go, since this repo is public.
  local private_overlay="${XDG_CONFIG_HOME:-$HOME/.config}/dotpickles/roles/$ROLE.jsonc"
  if [ -f "$private_overlay" ]; then
    servers_json=$(jq -c -n --argjson a "$servers_json" \
      --argjson b "$(read_json "$private_overlay" | jq -c '.mcpServers // {}')" '$a + $b')
  fi

  local names
  names=$(echo "$servers_json" | jq -r 'keys[]')
  if [ -z "$names" ]; then
    echo "  ℹ no MCP servers declared"
    return 0
  fi

  local name stale
  while IFS= read -r name; do
    if echo "$servers_json" | jq -e --arg n "$name" --arg r "$ROLE" '.[$n].excludeRoles // [] | index($r)' > /dev/null; then
      echo "  - $name (skipped for role '$ROLE')"
      continue
    fi

    local transport url
    stale=0
    transport=$(echo "$servers_json" | jq -r --arg n "$name" '.[$n].transport // "http"')
    url=$(echo "$servers_json" | jq -r --arg n "$name" '.[$n].url // ""')

    # `claude mcp get` connects to the server to report health (~30s each), so read ~/.claude.json instead.
    if jq -e --arg n "$name" '.mcpServers[$n] != null' "$HOME/.claude.json" > /dev/null 2>&1; then
      # Compare the user-scope entry's endpoint (url, or command + args) to the
      # manifest and re-register on drift, so a moved port doesn't leave a dead
      # URL behind. Headers are not compared: they hold resolved secrets.
      local want have
      want=$(echo "$servers_json" | jq -r --arg n "$name" \
        '.[$n] | if (.transport // "http") == "stdio" then ([.command] + (.args // [])) | join(" ") else (.url // "") end')
      have=$(jq -r --arg n "$name" \
        '.mcpServers[$n] // empty | if .type == "stdio" or (.url == null) then ([.command] + (.args // [])) | join(" ") else .url end' \
        "$HOME/.claude.json" 2> /dev/null) || have=""
      if [ -z "$have" ] || [ "$have" = "$want" ]; then
        echo "  ✓ $name (already registered)"
        continue
      fi
      echo "  ↻ $name changed ($have -> $want); re-registering"
      stale=1
    fi

    case "$transport" in
      http | sse)
        if [ -z "$url" ]; then
          echo "  ✗ $name: transport '$transport' requires a url; skipping" >&2
          continue
        fi
        # Header values may reference ${VAR}; resolve from the environment so
        # secrets never sit in a config file. Unset var skips the server.
        local header_args=() hname hvalue hvar unset_var=""
        while IFS=$'\t' read -r hname hvalue; do
          [ -z "$hname" ] && continue
          while [[ "$hvalue" =~ \$\{([A-Za-z_][A-Za-z0-9_]*)\} ]]; do
            hvar="${BASH_REMATCH[1]}"
            if [ -z "${!hvar:-}" ]; then
              unset_var="$hvar"
              break 2
            fi
            hvalue="${hvalue//\$\{$hvar\}/${!hvar}}"
          done
          header_args+=(--header "$hname: $hvalue")
        done < <(echo "$servers_json" | jq -r --arg n "$name" '.[$n].headers // {} | to_entries[] | [.key, .value] | @tsv')
        if [ -n "$unset_var" ]; then
          echo "  ✗ $name: header needs \$$unset_var, which is not set; skipping" >&2
          continue
        fi
        if [ "$stale" = 1 ]; then
          claude mcp remove "$name" -s user > /dev/null 2>&1 || {
            echo "  ✗ $name: could not remove stale entry; leaving it" >&2
            continue
          }
        fi
        echo "  + Registering $name ($transport -> $url)..."
        if claude mcp add --transport "$transport" "$name" "$url" "${header_args[@]}" --scope user > /dev/null 2>&1; then
          echo "    ✓ Added to user config"
        else
          echo "    ✗ Failed to register $name (continuing anyway)" >&2
        fi
        ;;
      stdio)
        local command
        command=$(echo "$servers_json" | jq -r --arg n "$name" '.[$n].command // ""')
        if [ -z "$command" ]; then
          echo "  ✗ $name: transport 'stdio' requires a command; skipping" >&2
          continue
        fi
        local args=()
        local arg
        while IFS= read -r arg; do
          args+=("$arg")
        done < <(echo "$servers_json" | jq -r --arg n "$name" '.[$n].args // [] | .[]')
        if [ "$stale" = 1 ]; then
          claude mcp remove "$name" -s user > /dev/null 2>&1 || {
            echo "  ✗ $name: could not remove stale entry; leaving it" >&2
            continue
          }
        fi
        echo "  + Registering $name (stdio -> $command${args[*]:+ ${args[*]}})..."
        if claude mcp add --scope user "$name" -- "$command" "${args[@]}" > /dev/null 2>&1; then
          echo "    ✓ Added to user config"
        else
          echo "    ✗ Failed to register $name (continuing anyway)" >&2
        fi
        ;;
      *)
        echo "  ✗ $name: unsupported transport '$transport' (only http/sse/stdio); skipping" >&2
        ;;
    esac
  done <<< "$names"
}

configure_mcp_servers

# Validate the active role's agent SSH identity (fail loud). Apply has already
# completed above, so this only affects the exit code -- config is never left
# half-written. Delegates to bin/check-agent-ssh-key, which validates local key
# files, Keychain, GitHub registration, live SSH auth, and (work role) per-org
# SAML SSO. The agent email is read from the role's gitconfig include so there's
# one source of truth. Runs only with --check-ssh, and is a no-op for a role
# with no agent identity.
validate_agent_ssh_key() {
  local agent_include="$DIR/home/.gitconfig.d/claude-agent-$ROLE"

  if [ -z "$CHECK_SSH" ]; then
    [ -f "$agent_include" ] && echo "ℹ Agent SSH key not checked. Run ./claudeconfig.sh --check-ssh to validate it."
    return 0
  fi

  echo "Validating agent SSH key..."
  if [ ! -f "$agent_include" ]; then
    echo "  ⏭  role '$ROLE' has no agent identity ($agent_include); nothing to validate"
    return 0
  fi

  local agent_email
  agent_email=$(git config --file "$agent_include" user.email 2> /dev/null || true)
  if [ -z "$agent_email" ]; then
    echo "  ✗ $agent_include has no user.email; cannot determine the agent identity to validate" >&2
    exit 1
  fi

  # The agent key path comes from the same include (signingkey), since the
  # identity name can differ from the role (e.g. home -> personal). This keeps
  # the gitconfig include the one source of truth; without it check-agent-ssh-key
  # would guess ~/.ssh/agents/$ROLE and miss the real key. See ADR 0035.
  local agent_key
  agent_key=$(git config --file "$agent_include" user.signingkey 2> /dev/null || true)

  echo "  Role '$ROLE' agent identity: $agent_email"
  local -a check_args=("$ROLE" --email "$agent_email")
  if [ -n "$agent_key" ]; then
    check_args+=(--key "$agent_key")
  fi
  if ! "$DIR/bin/check-agent-ssh-key" "${check_args[@]}"; then
    echo >&2
    echo "✗ Agent SSH key validation failed (see above)." >&2
    echo "  Fix the reported issue and re-run ./claudeconfig.sh --check-ssh." >&2
    exit 1
  fi
}

validate_agent_ssh_key

echo ""
echo "✓ Claude Code configuration complete"
echo "  Settings: $HOME/.claude/settings.json"
echo "  Role: $ROLE"
echo ""
echo "Note: Global skills are restored from ~/.agents/.skill-lock.json via skills.sh"
