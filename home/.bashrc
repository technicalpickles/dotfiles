# Kept in sync with home/.zshenv and config/fish/conf.d/dotpickles-role.fish.
# See doc/adr/0035, 0040, 0058.
if [[ -z "$DOTPICKLES_ROLE" ]]; then
  if [[ "$CLAUDE_CODE_REMOTE" == "true" ]]; then
    export DOTPICKLES_ROLE=claude-code-remote
  elif [[ "$CODER" == "true" ]]; then
    export DOTPICKLES_ROLE=work-coder
  elif [[ -f /.dockerenv ]] || grep -q 'docker\|lxc\|containerd' /proc/1/cgroup 2> /dev/null || [[ -n "$DOCKER_BUILD" ]]; then
    export DOTPICKLES_ROLE=container
  elif [[ "$(hostname)" =~ ^josh-nichols- ]]; then
    export DOTPICKLES_ROLE=work
  else
    export DOTPICKLES_ROLE=home
  fi
fi

# Enable the subsequent settings only in interactive sessions
case $- in
  *i*) ;;
  *)
    # Cloud agents run in bash, and Claude Code takes their PATH from sourcing
    # this file in a non-interactive shell, so mise has to be set up before the
    # return. Shims, not full activation: they follow each repo's versions
    # without a prompt hook, and beat the image's uv in ~/.local/bin. Then
    # ~/.pickles/bin goes first, as in .zshenv, so its wrappers beat the shims.
    # Gated to the cloud role: claude/roles/base.jsonc points the others at zsh,
    # where .zshenv does this.
    if [[ "$DOTPICKLES_ROLE" == claude-code-remote ]] && command -v mise > /dev/null 2>&1; then
      eval "$(mise activate bash --shims)"
      export PATH="$HOME/.pickles/bin:$PATH"
    fi
    return
    ;;
esac

# mise-managed tool paths (~/.local/bin, ~/bin, ~/.cargo/bin, etc. -- see
# config/mise/conf.d/path.toml) and runtime shims. fish and zsh already do
# this (config/fish/config.fish, home/.zshenv); bash never did.
#
# ~/.local/bin needs to be on PATH *before* the command -v check below: when
# mise itself is installed there (as in sandboxes without a system package),
# `command -v mise` can't find it and activation silently never runs. zsh
# sidesteps this with an unconditional PATH fixup at the end of .zshenv;
# mirror that here instead of depending on mise to bootstrap its own PATH.
if [[ -d "$HOME/.local/bin" ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

if command -v mise > /dev/null 2>&1; then
  eval "$(mise activate bash)"
fi

# Read by config/starship.toml's env_var.STARSHIP_CTX; mirrors config/fish/conf.d/starship-init.fish.
if [[ -f /.dockerenv || -n "$REMOTE_CONTAINERS" || -n "$CODESPACES" ]]; then
  export STARSHIP_CTX="$DOTPICKLES_ROLE | devcontainer"
else
  export STARSHIP_CTX="$DOTPICKLES_ROLE"
fi

# prime-agent: telemetry off on every role. On work-coder, hand it the Coder AI
# Bridge token per call. Mirrors config/fish/conf.d/prime-agent.fish (ADR 0069).
export PRIME_AGENT_TELEMETRY=0
if [[ "$DOTPICKLES_ROLE" == work-coder ]]; then
  prime-agent() {
    local settings=/etc/claude-code/managed-settings.d/10-coder.json
    if [[ -z "$PRIME_AGENT_CODER_AIGATEWAY_SESSION_TOKEN" && -r "$settings" ]]; then
      PRIME_AGENT_CODER_AIGATEWAY_SESSION_TOKEN="$(jq -r '.env.ANTHROPIC_AUTH_TOKEN // empty' "$settings")" \
        command prime-agent "$@"
    else
      command prime-agent "$@"
    fi
  }
fi

# Path to your oh-my-bash installation.
export OSH="$HOME/.oh-my-bash"

# Set name of the theme to load. Optionally, if you set this to "random"
# it'll load a random theme each time that oh-my-bash is loaded.
OSH_THEME="font"

# If you set OSH_THEME to "random", you can ignore themes you don't like.
# OMB_THEME_RANDOM_IGNORED=("powerbash10k" "wanelo")

# Uncomment the following line to use case-sensitive completion.
# OMB_CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion. Case
# sensitive completion must be off. _ and - will be interchangeable.
# OMB_HYPHEN_SENSITIVE="false"

# Uncomment the following line to disable bi-weekly auto-update checks.
DISABLE_AUTO_UPDATE="true"

# Uncomment the following line to change how often to auto-update (in days).
# export UPDATE_OSH_DAYS=13

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you don't want the repository to be considered dirty
# if there are untracked files.
# SCM_GIT_DISABLE_UNTRACKED_DIRTY="true"

# Uncomment the following line if you want to completely ignore the presence
# of untracked files in the repository.
# SCM_GIT_IGNORE_UNTRACKED="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.  One of the following values can
# be used to specify the timestamp format.
# * 'mm/dd/yyyy'     # mm/dd/yyyy + time
# * 'dd.mm.yyyy'     # dd.mm.yyyy + time
# * 'yyyy-mm-dd'     # yyyy-mm-dd + time
# * '[mm/dd/yyyy]'   # [mm/dd/yyyy] + [time] with colors
# * '[dd.mm.yyyy]'   # [dd.mm.yyyy] + [time] with colors
# * '[yyyy-mm-dd]'   # [yyyy-mm-dd] + [time] with colors
# If not set, the default value is 'yyyy-mm-dd'.
# HIST_STAMPS='yyyy-mm-dd'

# Uncomment the following line if you do not want OMB to overwrite the existing
# aliases by the default OMB aliases defined in lib/*.sh
# OMB_DEFAULT_ALIASES="check"

# Would you like to use another custom folder than $OSH/custom?
# OSH_CUSTOM=/path/to/new-custom-folder

# To disable the uses of "sudo" by oh-my-bash, please set "false" to
# this variable.  The default behavior for the empty value is "true".
OMB_USE_SUDO=true

# To enable/disable display of Python virtualenv and condaenv
# OMB_PROMPT_SHOW_PYTHON_VENV=true  # enable
# OMB_PROMPT_SHOW_PYTHON_VENV=false # disable

# Which completions would you like to load? (completions can be found in ~/.oh-my-bash/completions/*)
# Custom completions may be added to ~/.oh-my-bash/custom/completions/
# Example format: completions=(ssh git bundler gem pip pip3)
# Add wisely, as too many completions slow down shell startup.
completions=(
  git
  composer
  ssh
)

# Which aliases would you like to load? (aliases can be found in ~/.oh-my-bash/aliases/*)
# Custom aliases may be added to ~/.oh-my-bash/custom/aliases/
# Example format: aliases=(vagrant composer git-avh)
# Add wisely, as too many aliases slow down shell startup.
aliases=(
  general
)

# Which plugins would you like to load? (plugins can be found in ~/.oh-my-bash/plugins/*)
# Custom plugins may be added to ~/.oh-my-bash/custom/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(
  bashmarks
  brew
  colored-man-pages
  git
  starship
)

# Which plugins would you like to conditionally load? (plugins can be found in ~/.oh-my-bash/plugins/*)
# Custom plugins may be added to ~/.oh-my-bash/custom/plugins/
# Example format:
#  if [ "$DISPLAY" ] || [ "$SSH" ]; then
#      plugins+=(tmux-autoattach)
#  fi

if [[ -d "$OSH" ]]; then
  source "$OSH"/oh-my-bash.sh
fi
