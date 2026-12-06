[[ -x /opt/homebrew/bin/brew ]] && eval $(/opt/homebrew/bin/brew shellenv)

#export and load nvm
export NVM_DIR="$HOME/.nvm"
  [ -s "/opt/homebrew/opt/nvm/nvm.sh" ] && \. "/opt/homebrew/opt/nvm/nvm.sh"

[ -s "$HOME/.nvm/nvm.sh" ] && source $HOME/.nvm/nvm.sh

source ~/.orbstack/shell/init.zsh 2>/dev/null || :
