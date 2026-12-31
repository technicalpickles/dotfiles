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

# Args. SKIP_SSH_CHECK (flag or env) skips only the final agent SSH key
# validation, leaving config apply intact -- for offline runs and fresh setup,
# where the key isn't registered/SSO-authorized on GitHub yet.
SKIP_SSH_CHECK="${SKIP_SSH_CHECK:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --skip-ssh-check)
      SKIP_SSH_CHECK=1
      shift
      ;;
    -h | --help)
      echo "Usage: claudeconfig.sh [--skip-ssh-check]"
      echo
      echo "Applies Claude config for \$DOTPICKLES_ROLE (settings.json, marketplaces,"
      echo "symlinks), then validates the active role's agent SSH key (fail-loud)."
      echo
      echo "  --skip-ssh-check  apply config but skip agent SSH key validation"
      echo "                    (also: SKIP_SSH_CHECK=1). Use offline or mid-setup."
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

  # User-level skills kept in this repo, so they load in every project's session.
  for skill_dir in "$DIR"/claude/skills/*/; do
    [ -f "${skill_dir}SKILL.md" ] || continue
    link "claude/skills/$(basename "$skill_dir")" "$HOME/.claude/skills/$(basename "$skill_dir")"
  done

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

  link_steading_skills

  # pstack model overrides (loaded via the @ include in claude/CLAUDE.md; pstack
  # reads its session hook setting from the same path).
  link "claude/pstack-models.md" "$HOME/.claude/pstack-models.md"

  # Home playbooks: poteto-mode applies ~/.agents/playbooks/ overlays in every
  # repo, after its bundled playbook and before a repo's own .agents/playbooks/.
  mkdir -p "$HOME/.agents"
  link "agents/playbooks" "$HOME/.agents/playbooks"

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

# Skills for driving almanac, farmhand and mill from any session, home only.
# They live in their own repos' checkouts, so a `git pull` there updates them.
link_steading_skills() {
  local source name target
  for source in \
    "$HOME/github.com/technicalpickles/brinestead/.claude/skills/almanac-lead" \
    "$HOME/github.com/technicalpickles/brinestead/.claude/skills/mill-lead" \
    "$HOME/github.com/technicalpickles/brinestead/.claude/skills/review-batch" \
    "$HOME/github.com/steading-ai/mill/plugin/mill/skills/mill"; do
    name="$(basename "$source")"
    target="$HOME/.claude/skills/$name"
    if [ "$ROLE" != home ]; then
      if [ -L "$target" ] && [ "$(readlink "$target")" = "$source" ]; then
        rm "$target"
        echo "  - $name skill unlinked (role '$ROLE')"
      fi
    elif [ ! -f "$source/SKILL.md" ]; then
      echo "  - $name skill not found at $source, skipping"
    elif [ -L "$target" ] && [ "$(readlink "$target")" = "$source" ]; then
      echo "  ✓ $name skill already linked"
    elif [ -L "$target" ] && { [ ! -e "$target" ] || [[ "$(readlink "$target")" == */skills/"$name" ]]; }; then
      # Ours from before the source moved (or dangling): a link to a skill of the same name.
      # The old path can still resolve, so "dangling" alone would miss a rename.
      echo "  ✓ $name skill repointed from $(readlink "$target")"
      ln -sfn "$source" "$target"
    elif [ -e "$target" ] || [ -L "$target" ]; then
      echo "  ⚠ $target points elsewhere, leaving alone"
    else
      ln -s "$source" "$target"
      echo "  ✓ $name skill linked"
    fi
  done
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

  # Drop links to rules that no longer exist in the source (a deleted or
  # renamed rule file), so a retired rule stops loading.
  for file in "$rules_target"/*.md; do
    if [ -L "$file" ] && [ ! -e "$file" ] && [[ "$(readlink "$file")" == "$rules_source/"* ]]; then
      echo "  - $(basename "$file") -> unlinked (source removed)"
      rm "$file"
    fi
  done
}

# Check every source file's sandbox block before anything is written, so a bad type or a
# misspelled key stops the run with the file and key named. The private overlay is a role file too.
validate_sandbox_config() {
  local files=("$DIR"/claude/roles/*.jsonc "$DIR"/claude/stacks/*.jsonc)
  local overlay="${XDG_CONFIG_HOME:-$HOME/.config}/dotpickles/roles/$ROLE.jsonc"
  [ -f "$overlay" ] && files+=("$overlay")
  if ! "$DIR/scripts/check-claude-sandbox.sh" "${files[@]}"; then
    echo "Error: invalid sandbox config; no settings were written." >&2
    exit 1
  fi
}

validate_sandbox_config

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

# Append one source's autoMode arrays onto the accumulators generate_settings
# declares. Roles and stacks both feed through here, so a stack can carry the
# classifier rule for its own tool right next to the permissions entry for it
# (beans.jsonc owning both `Bash(beans:*)` lines, say).
merge_auto_mode() {
  local src="$1"
  local key
  for key in allow soft_deny hard_deny environment; do
    local var="auto_${key}"
    local incoming
    incoming=$(echo "$src" | jq ".autoMode.${key} // []")
    printf -v "$var" '%s' "$(echo "${!var}" | jq --argjson r "$incoming" '. + $r')"
  done
}

# Generate settings.json from roles/ + stacks/
generate_settings() {
  echo "Generating settings.json..."

  local settings_file="$HOME/.claude/settings.json"
  local temp_file="$(mktemp)"

  # Local-only keys preserved from existing settings across regenerations
  local local_keys=("enabledPlugins" "extraKnownMarketplaces" "pluginConfigs")

  # Extract local-only settings from existing file
  local local_settings="{}"
  if [ -f "$settings_file" ]; then
    for key in "${local_keys[@]}"; do
      if jq -e ".$key" "$settings_file" > /dev/null 2>&1; then
        local_settings=$(echo "$local_settings" | jq --argjson val "$(jq ".$key" "$settings_file")" ". + {\"$key\": \$val}")
      fi
    done
  fi

  # --- Load base role ---
  local base_role="$DIR/claude/roles/base.jsonc"
  if [ ! -f "$base_role" ]; then
    echo "Error: $base_role not found"
    exit 1
  fi

  local base_json
  base_json=$(read_json "$base_role")

  # Extract settings (everything except permissions, sandbox and autoMode --
  # all three are array-carrying and get concatenated across sources below,
  # not deep-merged, since jq's `*` replaces arrays wholesale)
  local merged_settings
  merged_settings=$(echo "$base_json" | jq 'del(.permissions, .sandbox, .autoMode, .requiresPrivateOverlay)')

  # Extract permissions arrays from base
  local merged_allow merged_ask merged_deny
  merged_allow=$(echo "$base_json" | jq '.permissions.allow // []')
  merged_ask=$(echo "$base_json" | jq '.permissions.ask // []')
  merged_deny=$(echo "$base_json" | jq '.permissions.deny // []')

  # Extract permissions scalars (e.g. defaultMode) from base
  local permissions_scalars
  permissions_scalars=$(echo "$base_json" | jq '.permissions // {} | del(.allow, .ask, .deny)')

  # Extract sandbox from base (scalars + arrays)
  local sandbox_scalars sandbox_hosts sandbox_write_paths
  sandbox_scalars=$(echo "$base_json" | jq '.sandbox // {} | del(.network.allowedDomains, .filesystem.allowWrite, .filesystem, .network) + (if .network then {network: (.network | del(.allowedDomains))} else {} end) | del(.network | nulls) | del(.filesystem | nulls)')
  sandbox_hosts=$(echo "$base_json" | jq '.sandbox.network.allowedDomains // []')
  sandbox_write_paths=$(echo "$base_json" | jq '.sandbox.filesystem.allowWrite // []')
  # allowRead carves paths back out of the harness's default credential-hiding
  # preset (~/.ssh, ~/.aws, ...). Concat-merged like allowWrite.
  local sandbox_read_paths
  sandbox_read_paths=$(echo "$base_json" | jq '.sandbox.filesystem.allowRead // []')

  # Extract auto mode classifier rules from base. These are plain-English
  # strings that Claude Code splices into the classifier's system prompt, so
  # they behave differently from every other array here -- see the ordering
  # note further down before touching this.
  local auto_allow auto_soft_deny auto_hard_deny auto_environment
  auto_allow=$(echo "$base_json" | jq '.autoMode.allow // []')
  auto_soft_deny=$(echo "$base_json" | jq '.autoMode.soft_deny // []')
  auto_hard_deny=$(echo "$base_json" | jq '.autoMode.hard_deny // []')
  auto_environment=$(echo "$base_json" | jq '.autoMode.environment // []')

  echo "  + Loaded base role"

  # --- Load active role (if not base) ---
  local role_file="$DIR/claude/roles/$ROLE.jsonc"
  # Loud guard: a missing role file silently drops all role-specific settings
  # (env like GIT_CONFIG_GLOBAL, sandbox rules). That used to fail quietly when
  # DOTPICKLES_ROLE and the role filenames drifted apart. See ADR 0031.
  if [ "$ROLE" != "base" ] && [ ! -f "$role_file" ]; then
    echo "  ⚠️  WARNING: role '$ROLE' has no role file ($role_file)." >&2
    echo "     No role-specific env (e.g. GIT_CONFIG_GLOBAL) or sandbox rules will apply." >&2
    echo "     Check DOTPICKLES_ROLE and claude/roles/ for a name mismatch." >&2
  fi
  # Declared out here (not inside the if) so the private-overlay guard further
  # down can still read requiresPrivateOverlay off it.
  local role_json="{}"
  if [ -f "$role_file" ] && [ "$ROLE" != "base" ]; then
    role_json=$(read_json "$role_file")

    # Deep merge settings keys (role overrides base)
    local role_settings
    role_settings=$(echo "$role_json" | jq 'del(.permissions, .sandbox, .autoMode, .requiresPrivateOverlay)')
    merged_settings=$(echo "$merged_settings" | jq --argjson role "$role_settings" '. * $role')
    # A role sets a top-level key to null to drop what base sets (the cloud role has no statusLine).
    merged_settings=$(echo "$merged_settings" | jq 'with_entries(select(.value != null))')

    # Concat permissions arrays (not deep merge, which would replace)
    merged_allow=$(echo "$merged_allow" | jq --argjson r "$(echo "$role_json" | jq '.permissions.allow // []')" '. + $r')
    merged_ask=$(echo "$merged_ask" | jq --argjson r "$(echo "$role_json" | jq '.permissions.ask // []')" '. + $r')
    merged_deny=$(echo "$merged_deny" | jq --argjson r "$(echo "$role_json" | jq '.permissions.deny // []')" '. + $r')

    # Merge permissions scalars from role (role overrides base)
    local role_permissions_scalars
    role_permissions_scalars=$(echo "$role_json" | jq '.permissions // {} | del(.allow, .ask, .deny)')
    permissions_scalars=$(echo "$permissions_scalars" | jq --argjson r "$role_permissions_scalars" '. * $r')

    # Merge sandbox scalars from role (role overrides base)
    local role_sandbox_scalars
    role_sandbox_scalars=$(echo "$role_json" | jq '.sandbox // {} | del(.network.allowedDomains, .filesystem.allowWrite, .filesystem, .network) + (if .network then {network: (.network | del(.allowedDomains))} else {} end) | del(.network | nulls) | del(.filesystem | nulls)')
    sandbox_scalars=$(echo "$sandbox_scalars" | jq --argjson r "$role_sandbox_scalars" '. * $r')

    # Concat sandbox arrays
    sandbox_hosts=$(echo "$sandbox_hosts" | jq --argjson r "$(echo "$role_json" | jq '.sandbox.network.allowedDomains // []')" '. + $r')
    sandbox_write_paths=$(echo "$sandbox_write_paths" | jq --argjson r "$(echo "$role_json" | jq '.sandbox.filesystem.allowWrite // []')" '. + $r')
    sandbox_read_paths=$(echo "$sandbox_read_paths" | jq --argjson r "$(echo "$role_json" | jq '.sandbox.filesystem.allowRead // []')" '. + $r')

    # Concat auto mode rules (role appends to base, never replaces it)
    merge_auto_mode "$role_json"

    echo "  + Loaded $ROLE role"
  fi

  # --- Load stacks (sorted for determinism) ---
  for stack_file in "$DIR"/claude/stacks/*.jsonc; do
    [ -f "$stack_file" ] || continue
    local stack_name
    stack_name=$(basename "$stack_file" .jsonc)
    local stack_json
    stack_json=$(read_json "$stack_file")
    if echo "$stack_json" | jq -e --arg role "$ROLE" '(.excludeRoles // []) | index($role)' > /dev/null; then
      echo "  - Skipped $stack_name stack (excluded for $ROLE)"
      continue
    fi

    # Merge sandbox scalars from stack (stack overrides base/role; deep-merged
    # so e.g. a stack's network.allowMachLookup doesn't clobber base's
    # network.allowAllUnixSockets). Stacks previously could only contribute
    # sandbox array entries (allowedDomains, allowWrite) -- a stack needing a
    # network scalar like allowMachLookup (xcode.jsonc, for CoreSimulatorService
    # XPC) had no way to set it.
    local stack_sandbox_scalars
    stack_sandbox_scalars=$(echo "$stack_json" | jq '.sandbox // {} | del(.network.allowedDomains, .filesystem.allowWrite, .filesystem, .network) + (if .network then {network: (.network | del(.allowedDomains))} else {} end) | del(.network | nulls) | del(.filesystem | nulls)')
    sandbox_scalars=$(echo "$sandbox_scalars" | jq --argjson s "$stack_sandbox_scalars" '. * $s')

    # Concat permissions
    merged_allow=$(echo "$merged_allow" | jq --argjson s "$(echo "$stack_json" | jq '.permissions.allow // []')" '. + $s')
    merged_ask=$(echo "$merged_ask" | jq --argjson s "$(echo "$stack_json" | jq '.permissions.ask // []')" '. + $s')
    merged_deny=$(echo "$merged_deny" | jq --argjson s "$(echo "$stack_json" | jq '.permissions.deny // []')" '. + $s')

    # Concat sandbox arrays
    sandbox_hosts=$(echo "$sandbox_hosts" | jq --argjson s "$(echo "$stack_json" | jq '.sandbox.network.allowedDomains // []')" '. + $s')
    sandbox_write_paths=$(echo "$sandbox_write_paths" | jq --argjson s "$(echo "$stack_json" | jq '.sandbox.filesystem.allowWrite // []')" '. + $s')
    sandbox_read_paths=$(echo "$sandbox_read_paths" | jq --argjson s "$(echo "$stack_json" | jq '.sandbox.filesystem.allowRead // []')" '. + $s')

    # Concat auto mode rules
    merge_auto_mode "$stack_json"

    echo "  + Merged $stack_name stack"
  done

  # --- Load the private overlay, if there is one ---
  #
  # An optional role file kept OUTSIDE this repo, for config that is real but
  # cannot be public. The case that forced it: autoMode.environment tells the
  # classifier who you work for, which hosts are internal, and which namespaces
  # are protected. base.jsonc carries the shipped "None configured" text for
  # those slots, which is true under the home role and dangerously wrong under
  # work -- a classifier told there is no organization reads an upload to a
  # company host as an upload to a stranger. Filling those slots in means
  # naming internal infrastructure, and this repo is public.
  #
  # Deliberately not a gitignored file in claude/roles/: this survives a fresh
  # clone of dotfiles, and there is no `git add -f` that can leak it.
  #
  # It is a full role file, not an autoMode-only one -- same schema, same merge
  # rules -- and it is applied LAST so it wins over base, role and stacks alike.
  local private_overlay="${XDG_CONFIG_HOME:-$HOME/.config}/dotpickles/roles/$ROLE.jsonc"
  if [ -f "$private_overlay" ]; then
    local overlay_json
    overlay_json=$(read_json "$private_overlay")

    local overlay_settings
    overlay_settings=$(echo "$overlay_json" | jq 'del(.permissions, .sandbox, .autoMode, .requiresPrivateOverlay, .mcpServers, .hooks, .marketplaces, .installPlugins)')
    merged_settings=$(echo "$merged_settings" | jq --argjson o "$overlay_settings" '. * $o')

    # Append overlay hooks per event rather than replacing the event's array
    # (a plain deep merge would drop every hook the base and role defined),
    # skipping entries already present. Lets the overlay carry hooks that
    # name machine-specific paths without dropping the ones a tool installs.
    merged_settings=$(echo "$merged_settings" | jq --argjson o "$(echo "$overlay_json" | jq '.hooks // {}')" '
      reduce ($o | keys[]) as $event (.;
        .hooks[$event] = reduce (($o[$event])[]) as $h ((.hooks[$event] // []); if index([$h]) then . else . + [$h] end))')

    merged_allow=$(echo "$merged_allow" | jq --argjson o "$(echo "$overlay_json" | jq '.permissions.allow // []')" '. + $o')
    merged_ask=$(echo "$merged_ask" | jq --argjson o "$(echo "$overlay_json" | jq '.permissions.ask // []')" '. + $o')
    merged_deny=$(echo "$merged_deny" | jq --argjson o "$(echo "$overlay_json" | jq '.permissions.deny // []')" '. + $o')

    local overlay_permissions_scalars
    overlay_permissions_scalars=$(echo "$overlay_json" | jq '.permissions // {} | del(.allow, .ask, .deny)')
    permissions_scalars=$(echo "$permissions_scalars" | jq --argjson o "$overlay_permissions_scalars" '. * $o')

    local overlay_sandbox_scalars
    overlay_sandbox_scalars=$(echo "$overlay_json" | jq '.sandbox // {} | del(.network.allowedDomains, .filesystem.allowWrite, .filesystem, .network) + (if .network then {network: (.network | del(.allowedDomains))} else {} end) | del(.network | nulls) | del(.filesystem | nulls)')
    sandbox_scalars=$(echo "$sandbox_scalars" | jq --argjson o "$overlay_sandbox_scalars" '. * $o')

    sandbox_hosts=$(echo "$sandbox_hosts" | jq --argjson o "$(echo "$overlay_json" | jq '.sandbox.network.allowedDomains // []')" '. + $o')
    sandbox_write_paths=$(echo "$sandbox_write_paths" | jq --argjson o "$(echo "$overlay_json" | jq '.sandbox.filesystem.allowWrite // []')" '. + $o')
    sandbox_read_paths=$(echo "$sandbox_read_paths" | jq --argjson o "$(echo "$overlay_json" | jq '.sandbox.filesystem.allowRead // []')" '. + $o')

    merge_auto_mode "$overlay_json"

    echo "  + Loaded private overlay ($private_overlay)"
  elif [ "$(echo "$role_json" | jq -r '.requiresPrivateOverlay // false')" = "true" ]; then
    # Loud guard, same reasoning as the missing-role-file warning above: the
    # failure is silent and points the wrong way. Without the overlay the
    # classifier keeps base.jsonc's "None configured" answers and treats an
    # internal host like any host on the internet.
    echo "  ⚠️  WARNING: role '$ROLE' declares requiresPrivateOverlay, but" >&2
    echo "     $private_overlay does not exist." >&2
    echo "     Settings will generate with base.jsonc's placeholder autoMode" >&2
    echo "     environment ('Organization: None configured' and friends), which" >&2
    echo "     is wrong for this role. See doc/adr/0056-auto-mode-classifier-rules-in-role-sources.md" >&2
  fi

  # Deduplicate and sort all arrays
  merged_allow=$(echo "$merged_allow" | jq 'unique | sort')
  merged_ask=$(echo "$merged_ask" | jq 'unique | sort')
  merged_deny=$(echo "$merged_deny" | jq 'unique | sort')
  sandbox_hosts=$(echo "$sandbox_hosts" | jq 'unique | sort')
  sandbox_write_paths=$(echo "$sandbox_write_paths" | jq 'unique | sort')
  sandbox_read_paths=$(echo "$sandbox_read_paths" | jq 'unique | sort')

  # Auto mode arrays are ORDER-SENSITIVE. Do NOT `sort` them the way the
  # permissions and sandbox arrays above are sorted.
  #
  # Two reasons:
  #
  # 1. "$defaults" is a splice point, not a flag. Claude Code's settings
  #    schema describes it as "include the literal string \"$defaults\" to
  #    inherit the built-in rules at that position" -- the shipped rules get
  #    spliced in where the entry sits, so moving it moves them.
  # 2. autoMode.environment is a structured document, not a set. Its
  #    "### Org-wide" / "### User-specific" entries are section headers that
  #    group the lines following them. Sorting scatters lines out from under
  #    their headers and the classifier reads the wreckage as one flat list.
  #
  # So: concatenate base -> role -> stacks in source order and dedupe keeping
  # the FIRST occurrence. jq's `unique` keeps one of each but sorts as a side
  # effect, which is the one thing we can't do, hence the reduce.
  local dedupe_keep_first='reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end)'
  auto_allow=$(echo "$auto_allow" | jq "$dedupe_keep_first")
  auto_soft_deny=$(echo "$auto_soft_deny" | jq "$dedupe_keep_first")
  auto_hard_deny=$(echo "$auto_hard_deny" | jq "$dedupe_keep_first")

  # autoMode.environment needs more than concatenation: it is header-grouped,
  # not a flat list. Claude Code's setup writes exactly two sections,
  # "### Org-wide" and "### User-specific", each holding "**Label**: value"
  # bullets drawn from a fixed label list. Plain concatenation would land
  # home.jsonc's Org-wide bullets after base.jsonc's User-specific ones and
  # the classifier would read them under the wrong heading.
  #
  # So regroup by section. Within a section, a later source's bullet REPLACES
  # an earlier source's bullet carrying the same **Label**, in the position
  # the earlier one established -- role beats base, the same way role beats
  # base for every scalar in this script, which is what lets base.jsonc hold
  # the role-invariant facts and home/work override just the ones that differ.
  # Unlabelled lines (the "routine under <user>/..." qualifiers) have no key
  # to collide on, so they dedupe on exact text and keep first-seen order.
  local regroup_environment='
    def lbl: if type == "string" then (capture("^\\*\\*(?<l>[^*]+)\\*\\*\\s*:") | .l)? // null else null end;
    reduce .[] as $x (
      {cur: null, order: [], sec: {}};
      if ($x | startswith("### ")) then
        .cur = $x
        | (if (.order | index([$x])) then . else .order += [$x] end)
        | .sec[$x] = (.sec[$x] // [])
      else
        (.cur // "### Org-wide") as $c
        | (if (.order | index([$c])) then . else .order += [$c] end)
        | .sec[$c] = (.sec[$c] // [])
        | ($x | lbl) as $k
        | if $k == null then
            (if (.sec[$c] | index([$x])) then . else .sec[$c] += [$x] end)
          else
            (.sec[$c] | map(lbl) | index([$k])) as $i
            | if $i == null then .sec[$c] += [$x] else .sec[$c][$i] = $x end
          end
      end
    )
    | [ .order[] as $h | ([$h] + .sec[$h])[] ]'
  auto_environment=$(echo "$auto_environment" | jq "$regroup_environment")

  # A non-empty allow/soft_deny/hard_deny array WITHOUT "$defaults" silently
  # replaces the shipped classifier rules instead of extending them -- i.e. a
  # stack that adds one narrow allow rule would drop every built-in rule with
  # it. Claude Code rejects that on its own write path; nothing stops us from
  # generating it, so guard here. environment never carries "$defaults".
  local guard_defaults='if length > 0 and (index(["$defaults"]) | not) then ["$defaults"] + . else . end'
  auto_allow=$(echo "$auto_allow" | jq "$guard_defaults")
  auto_soft_deny=$(echo "$auto_soft_deny" | jq "$guard_defaults")
  auto_hard_deny=$(echo "$auto_hard_deny" | jq "$guard_defaults")

  # Assemble the block, dropping empty sections and the whole key when no
  # source contributed anything (an empty array is a validation error, and an
  # absent autoMode key is what "just use the shipped defaults" looks like).
  local auto_mode
  auto_mode=$(jq -n \
    --argjson allow "$auto_allow" \
    --argjson soft_deny "$auto_soft_deny" \
    --argjson hard_deny "$auto_hard_deny" \
    --argjson environment "$auto_environment" \
    '{allow: $allow, soft_deny: $soft_deny, hard_deny: $hard_deny, environment: $environment}
     | with_entries(select(.value | length > 0))')

  # macOS: /tmp, /var and /etc are symlinks into /private, and the Seatbelt
  # sandbox matches the *resolved* path. An allowWrite entry spelled "/tmp"
  # therefore never matches anything -- the write lands on /private/tmp and
  # falls outside the rule. Claude Code works around this for its own session
  # dirs by registering both spellings (you can see "/tmp/claude" and
  # "/private/tmp/claude" side by side in the resolved config); user entries
  # get no such treatment. So mirror it here: every /tmp|/var|/etc entry gets
  # a /private twin. Keeping both spellings means base.jsonc stays portable --
  # on Linux /tmp is a real directory and the plain entry is the one that works.
  #
  # Verified 2026-08-24: with only "/tmp" allowlisted, `echo hi > /tmp/x` and
  # `echo hi > /private/tmp/x` both EPERM. Add "/private/tmp" and both succeed.
  if [ "$(uname)" = "Darwin" ]; then
    sandbox_write_paths=$(echo "$sandbox_write_paths" | jq '
      map(select(test("^/(tmp|var|etc)(/|$)")) | "/private" + .) + . | unique | sort')

    # macOS mktemp(1) with no template uses confstr(_CS_DARWIN_USER_TEMP_DIR),
    # not $TMPDIR, so it ignores the writable session temp dir Claude Code sets
    # up and lands in /var/folders/<hash>/T instead. That is what made
    # claudeconfig.sh itself unrunnable under the sandbox. The path is
    # per-user/per-machine, so compute it rather than hardcoding.
    local darwin_tmp
    darwin_tmp="/private$(getconf DARWIN_USER_TEMP_DIR)"
    darwin_tmp="${darwin_tmp%/}"
    sandbox_write_paths=$(echo "$sandbox_write_paths" | jq --arg t "$darwin_tmp" '. + [$t] | unique | sort')

    # Sibling of the above: DARWIN_USER_CACHE_DIR (/var/folders/<hash>/C) is
    # where clang's ModuleCache and xcrun_db live. Without it, swiftc fails
    # with "unable to open output file ...SwiftShims.pcm: Operation not
    # permitted" on every sandboxed build. See dotfiles-b6gd.
    local darwin_cache
    darwin_cache="/private$(getconf DARWIN_USER_CACHE_DIR)"
    darwin_cache="${darwin_cache%/}"
    sandbox_write_paths=$(echo "$sandbox_write_paths" | jq --arg c "$darwin_cache" '. + [$c] | unique | sort')
  fi

  # allowedDomains entries must be bare hostnames (optionally with a port).
  # A stray "domain:" prefix (WebFetch permission syntax) or a URL path makes
  # Claude Code discard the entire allowedDomains array on its next rewrite of
  # settings.json, silently emptying the network allowlist.
  local bad_hosts
  bad_hosts=$(echo "$sandbox_hosts" | jq -r '.[] | select(test("^[A-Za-z0-9*]([A-Za-z0-9._-]*)(:[0-9]+)?$") | not)')
  if [ -n "$bad_hosts" ]; then
    echo "Error: invalid sandbox.network.allowedDomains entries (bare hostnames only):"
    echo "$bad_hosts" | sed 's/^/    /'
    exit 1
  fi

  # Assemble final JSON: settings + permissions + sandbox
  local final_settings
  final_settings=$(echo "$merged_settings" | jq \
    --argjson allow "$merged_allow" \
    --argjson ask "$merged_ask" \
    --argjson deny "$merged_deny" \
    --argjson perm_scalars "$permissions_scalars" \
    --argjson sandbox_scalars "$sandbox_scalars" \
    --argjson hosts "$sandbox_hosts" \
    --argjson write_paths "$sandbox_write_paths" \
    --argjson read_paths "$sandbox_read_paths" \
    --argjson auto_mode "$auto_mode" \
    '. + {
      permissions: ($perm_scalars + {allow: $allow, ask: $ask, deny: $deny}),
      sandbox: ($sandbox_scalars + {
        network: ($sandbox_scalars.network // {} | . + {allowedDomains: $hosts}),
        filesystem: ({allowWrite: $write_paths} + (if ($read_paths | length) > 0 then {allowRead: $read_paths} else {} end))
      })
    }
    + (if ($auto_mode | length) > 0 then {autoMode: $auto_mode} else {} end)')

  # Merge in local-only settings
  final_settings=$(echo "$final_settings" | jq --argjson local "$local_settings" '. * $local')

  # Expand leading ~/ in .env string values. GIT_CONFIG_GLOBAL and similar
  # don't expand ~, so JSONC stays portable and we resolve to absolute paths
  # here before writing settings.json.
  final_settings=$(echo "$final_settings" | jq --arg home "$HOME" '
    if .env then
      .env |= with_entries(
        if (.value | type) == "string" and (.value | startswith("~/"))
        then .value = ($home + (.value | ltrimstr("~")))
        else .
        end
      )
    else . end
  ')

  # Write to temp file and validate
  echo "$final_settings" > "$temp_file"
  if ! jq empty "$temp_file" 2> /dev/null; then
    echo "Error: Generated invalid JSON"
    rm "$temp_file"
    exit 1
  fi

  # Backup existing settings (first time only)
  if [ -f "$settings_file" ] && [ ! -f "$settings_file.backup" ]; then
    cp "$settings_file" "$settings_file.backup"
    echo "  ℹ Backed up existing settings to $settings_file.backup"
  fi

  # Move temp file to final location
  mv "$temp_file" "$settings_file"
  echo "  ✓ Settings generated successfully"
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

# Rex (superlogical.com/rex) merges its SessionStart hook into settings.json, so like herdr it's
# reinstalled every run. Outside Rex terminals on macOS the CLI is only in the app bundle.
rex_bin() {
  if command_available rex; then
    command -v rex
    return
  fi
  local candidate
  for candidate in \
    "${REX_BIN_DIR:+$REX_BIN_DIR/rex}" \
    "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex" \
    "/Applications/Rex Beta.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
      echo "$candidate"
      return
    fi
  done
  return 1
}

install_rex_claude_integration() {
  local rex skill_md="$HOME/.claude/skills/rex/SKILL.md"
  if ! rex=$(rex_bin); then
    # The hook went away with the regenerated settings.json; the skill would linger and point at a missing CLI.
    if grep -qs 'Installed by "rex skill setup"' "$skill_md"; then
      rm -rf "$HOME/.claude/skills/rex"
      echo "  → removed stale rex skill (rex not installed)"
    fi
    return 0
  fi

  echo "Installing Rex Claude integration..."
  if "$rex" skill setup --agent claude > /dev/null; then
    echo "  ✓ rex skill and session hook installed"
  else
    echo "  ✗ rex skill setup failed (continuing anyway)" >&2
  fi
}

install_rex_claude_integration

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

    if claude mcp get "$name" > /dev/null 2>&1; then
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
# one source of truth. Skipped when the role has no agent identity, or when
# --skip-ssh-check / SKIP_SSH_CHECK=1 is set.
validate_agent_ssh_key() {
  echo "Validating agent SSH key..."

  if [ -n "$SKIP_SSH_CHECK" ]; then
    echo "  ⏭  skipped (--skip-ssh-check)"
    return 0
  fi

  local agent_include="$DIR/home/.gitconfig.d/claude-agent-$ROLE"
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
    echo "  Fix the reported issue, or re-run with --skip-ssh-check to apply without validating." >&2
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
