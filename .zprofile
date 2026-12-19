# Login environment for macOS and Linux.

# Load Nix even if the system login files have changed.
[[ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]] && \
  . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh

# Homebrew and its Node and Python commands.
if [[ $OSTYPE == darwin* ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)" 2>/dev/null || true
  export PATH="/opt/homebrew/opt/node@22/bin:$PATH"
  export PATH="/opt/homebrew/opt/python@3.14/libexec/bin:$PATH"
fi

# User tools and editor defaults.
export PATH="$HOME/.cargo/bin:$PATH"
export EDITOR="vim"
export VISUAL="$EDITOR"
[[ -f "$HOME/.local/bin/env" ]] && . "$HOME/.local/bin/env"

# OrbStack command-line tools and shell integration.
if [[ $OSTYPE == darwin* && -f ~/.orbstack/shell/init.zsh ]]; then
  source ~/.orbstack/shell/init.zsh 2>/dev/null || :
fi
