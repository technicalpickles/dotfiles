# Pickletown workspace manager

# Keep pickleton's mise.toml pins out of the repos tracked under it. Why, and
# where else this is set: home/.zshenv.
set -gx MISE_CEILING_PATHS "~/pickleton/repos:~/workspace/pickleton/repos"

# Adds ~/pickleton/cli/bin to PATH so `pickletown` and `pt` are available
if test -d "$HOME/pickleton/cli/bin"
    fish_add_path --global "$HOME/pickleton/cli/bin"
end
