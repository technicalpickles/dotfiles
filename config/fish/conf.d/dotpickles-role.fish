# Set DOTPICKLES_ROLE early.
#
# This lives in conf.d/ (not config.fish) on purpose: fish sources conf.d/*.fish
# BEFORE config.fish, and conf.d files load alphabetically. The starship prompt
# (conf.d/starship-init.fish) reads DOTPICKLES_ROLE to build STARSHIP_CTX, so the
# role must be set before it runs. "dotpickles-role" sorts before "starship-init",
# so this wins. Setting it in config.fish would be too late and the prompt would
# fall back to its default, showing the wrong role.
#
# Canonical role names are "home" / "work" / "work-coder" / "container" /
# "claude-code-remote" (see doc/adr/0035-canonical-dotpickles-role-names.md,
# 0040, 0058, 0081). Precedence: claude-code-remote (cloud is also a container,
# so it must win) -> work-coder (Coder workspace) -> container ->
# ~/.config/dotpickles-role -> work (name) -> home. The name is scutil's
# LocalHostName where scutil exists (macOS; /usr/sbin/scutil even when /usr/sbin
# isn't on PATH), never `hostname`: reverse DNS can
# give it a stale name. Kept in sync with functions.sh, home/.zshenv and
# home/.bashrc.
function _dotpickles_local_hostname
    set -l scutil_bin /usr/sbin/scutil
    set -q DOTPICKLES_SCUTIL; and set scutil_bin $DOTPICKLES_SCUTIL
    if type -q scutil
        scutil --get LocalHostName 2>/dev/null
    else if test -x $scutil_bin
        $scutil_bin --get LocalHostName 2>/dev/null
    else
        hostname
    end
end

if not set -q DOTPICKLES_ROLE
    set -l file_role
    if test -r $HOME/.config/dotpickles-role
        read file_role <$HOME/.config/dotpickles-role
        set file_role (string trim -- "$file_role")
        contains -- "$file_role" home work work-coder container claude-code-remote; or set file_role
    end
    if test "$CLAUDE_CODE_REMOTE" = true
        set -gx DOTPICKLES_ROLE claude-code-remote
    else if test "$CODER" = true
        set -gx DOTPICKLES_ROLE work-coder
    else if test -f /.dockerenv; or grep -q 'docker\|lxc\|containerd' /proc/1/cgroup 2>/dev/null; or set -q DOCKER_BUILD
        set -gx DOTPICKLES_ROLE container
    else if test -n "$file_role"
        set -gx DOTPICKLES_ROLE $file_role
    else if string match --quiet --regex '^josh-nichols-' (_dotpickles_local_hostname)
        set -gx DOTPICKLES_ROLE work
    else
        set -gx DOTPICKLES_ROLE home
    end
end

functions -e _dotpickles_local_hostname
