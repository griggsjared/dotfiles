# FZF configuration and related functions

# Source fzf
command -v fzf &>/dev/null && source <(fzf --zsh)

# FZF color scheme using terminal ANSI colors
export FZF_DEFAULT_OPTS="
  --color=bg:-1,bg+:-1,preview-bg:-1,input-bg:-1,header-bg:-1
  --color=fg:white,hl:yellow
  --color=fg+:white,hl+:yellow
  --color=info:cyan,prompt:magenta,pointer:red
  --color=marker:green,spinner:yellow,header:cyan
  --color=border:white,label:white,query:white
  --gutter=' '
  --reverse
  --height=~100%
"

# vf (vim find) function to find files with fzf and open in neovim
vf() {
  local initial_query="$1"
  local file
  file="$(fzf --query="$initial_query" --height=40% --ansi --preview='bat --style=numbers --color=always {}' --preview-window=right:60%:wrap)"
  if [ -z "$file" ]; then
    return 0
  fi
  nvim -- "$file"
}
