# Point zsh at the XDG config dir. Must live in ~/.zshenv: it is the only file
# zsh reads from $HOME for every shell (login or not), before ZDOTDIR is known.
export ZDOTDIR="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
