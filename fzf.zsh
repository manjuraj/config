if [[ -x "$HOME/.fzf/bin/fzf" && ":$PATH:" != *":$HOME/.fzf/bin:"* ]]; then
  export PATH="${PATH:+$PATH:}$HOME/.fzf/bin"
fi

if [[ -o zle ]] && command -v fzf >/dev/null; then
  source <(fzf --zsh)
fi
