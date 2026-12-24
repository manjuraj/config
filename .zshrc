# Interactive shell configuration for macOS and Linux.

# History and shell options.
HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=200000
SAVEHIST=200000
setopt share_history hist_ignore_all_dups \
       hist_expire_dups_first hist_ignore_space hist_verify

setopt autocd interactivecomments no_beep PROMPT_SUBST

# Key bindings.
bindkey -e
bindkey '^U' backward-kill-line
bindkey '^K' kill-line

# Named directories.
hash -d dev="$HOME/Development"
hash -d c="$HOME/Development/config"
hash -d m="$HOME/Development/Mad-Labs"
hash -d flake="$HOME/Development/flake"
hash -d cvl="$HOME/Development/Crestview-Labs"

case $OSTYPE in
  darwin*)
    hash -d m1="$HOME/Development/Mad-Labs/m1"
    hash -d m2="$HOME/Development/Mad-Labs/m2"
    hash -d m3="$HOME/Development/Mad-Labs/m3"
    hash -d m4="$HOME/Development/Mad-Labs/m4"
    hash -d m5="$HOME/Development/Mad-Labs/m5"
    hash -d notes="$HOME/manjunath.br@gmail.com - Google Drive/My Drive/notes"
    ;;
  linux*)
    hash -d n="$HOME/Development/Mad-Labs"
    hash -d n1="$HOME/Development/Mad-Labs/n1"
    hash -d n2="$HOME/Development/Mad-Labs/n2"
    hash -d n3="$HOME/Development/Mad-Labs/n3"
    hash -d n4="$HOME/Development/Mad-Labs/n4"
    hash -d n5="$HOME/Development/Mad-Labs/n5"
    ;;
esac

# Command shortcuts.
if ls --color=auto / &>/dev/null; then
  alias ls='ls --color=auto'  # GNU (nix coreutils)
else
  alias ls='ls -G'            # BSD (macOS)
fi
alias ll='ls -lh'
alias la='ls -A'
alias lla='ls -lha'
alias lsd='ls -d */'
alias c='printf "\e[H\e[2J\e[3J"'
alias grep='grep --color=auto'
alias cpr='rsync -ah --progress'

# Tool maintenance.
nix-cleanup() {
  printf 'Nix store before:\n'
  du -sh /nix/store

  printf '\nDeleting old user profile generations...\n'
  nix-collect-garbage -d

  printf '\nDeleting old root/system profile generations...\n'
  sudo nix-collect-garbage -d

  printf '\nOptimising store paths...\n'
  nix store optimise

  printf '\nNix store after:\n'
  du -sh /nix/store
}

# macOS shortcuts and cache maintenance.
if [[ $OSTYPE == darwin* ]]; then
  alias chrome="open -a 'Google Chrome'"

  sccache-reset() {
    sccache --stop-server
    rm -rf "$HOME/Library/Caches/Mozilla.sccache"
    sccache --start-server
  }
fi

# Markdown preview with optional Mermaid conversion.
glow_p() {
  LESS="-M +Gg" glow -p -w "$COLUMNS" "${1:--}"
}
alias gp='glow_p'

glow_pm() {
  python3 -c '
import re, subprocess, sys
s = open(sys.argv[1]).read()
def convert(m):
    r = subprocess.run(
        ["npx", "-y", "mermaid-ascii", "-f", "-", "-x", "1", "-y", "1", "-p", "0"],
        input=m.group(1), capture_output=True, text=True
    )
    return "```\n" + r.stdout + "```"
print(re.sub(r"```mermaid\n(.*?)```", convert, s, flags=re.S))
' "$1" | glow_p
}
alias gpm='glow_pm'

# Prompt with the path and Git status above the input line.
autoload -Uz vcs_info add-zsh-hook

VIRTUAL_ENV_DISABLE_PROMPT=1  # we handle venv display ourselves

zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:*' check-for-changes true
zstyle ':vcs_info:git:*' stagedstr '%F{green}+%f'
zstyle ':vcs_info:git:*' unstagedstr '%F{red}*%f'
zstyle ':vcs_info:git:*' formats ' %F{yellow}%b%f%u%c'
zstyle ':vcs_info:git:*' actionformats ' %F{yellow}%b%f %F{red}(%a)%f%u%c'

_my_prompt_precmd() {
  vcs_info
  # Show ! for untracked files.
  _prompt_untracked=''
  if git rev-parse --is-inside-work-tree &>/dev/null && [[ -n $(git ls-files --others --exclude-standard 2>/dev/null | head -1) ]]; then
    _prompt_untracked='%F{white}!%f'
  fi
  PROMPT='%F{blue}%~%f${vcs_info_msg_0_}${_prompt_untracked}
%(?.%F{green}.%F{red})❯%f '

  if [[ -n $IN_NIX_SHELL ]]; then
    PROMPT="%F{magenta}(nix)%f ${PROMPT}"
  fi

  if [[ -n $VIRTUAL_ENV ]]; then
    PROMPT="%F{green}(${VIRTUAL_ENV:t})%f ${PROMPT}"
  fi
}
add-zsh-hook precmd _my_prompt_precmd

# Check older completion caches for changes.
autoload -Uz compinit
_recent_compdump=( "${ZDOTDIR:-$HOME}/.zcompdump"(N.mh-24) )
if (( ${#_recent_compdump} )); then
  compinit -C
else
  compinit
fi
unset _recent_compdump

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# fzf search, preview and key bindings.
export FZF_DEFAULT_COMMAND='rg --files --hidden -g "!.git/*" -I'
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_CTRL_T_OPTS='--preview "bat --style=numbers --line-range=:200 --color=always {} 2>/dev/null || head -n 200 {}"'
[[ -f ~/.fzf.zsh ]] && source ~/.fzf.zsh

# Load optional integrations in order. Syntax highlighting comes last.
[[ $OSTYPE == darwin* && -f /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && \
  source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh

if (( $+commands[direnv] )); then
  eval "$(direnv hook zsh)"
fi

if [[ $OSTYPE == darwin* && -f /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi
