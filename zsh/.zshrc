# Per-machine secrets/prefs outside this repo, loaded first; create the folder 700, files 600
for f in "$HOME/.zsh-local"/*.zsh(N); do source "$f"; done
unset f

# Core ZSH configuration - must load first
source "$HOME/.zsh/init.zsh"

# UI configuration
source "$HOME/.zsh/prompt.zsh"
source "$HOME/.zsh/keybindings.zsh"

# Tool-specific configuration
source "$HOME/.zsh/fzf.zsh"
source "$HOME/.zsh/git.zsh"
source "$HOME/.zsh/editor.zsh"
source "$HOME/.zsh/navigation.zsh"
source "$HOME/.zsh/php.zsh"
source "$HOME/.zsh/rtm.zsh"

# Environment must load last (PATH additions, etc.)
source "$HOME/.zsh/env.zsh"
