for brew_bin in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    [[ -x $brew_bin ]] && { eval $($brew_bin shellenv); break }
done
unset brew_bin

# nvm loads lazily: the default node's bin dir is added to PATH here, and
# nvm.sh is sourced the first time `nvm` is called.
export NVM_DIR="$HOME/.nvm"
_nvm_node=("$NVM_DIR"/versions/node/v*(/OnN))
[[ -r "$NVM_DIR/alias/default" ]] && _nvm_alias="$(<"$NVM_DIR/alias/default")"
# alias/default is only usable when it names a version; other rules (lts/*)
# would need nvm itself, so the newest installed version is used instead.
[[ ${_nvm_alias#v} == <->* ]] && _nvm_node=("$NVM_DIR/versions/node/v${_nvm_alias#v}")
[[ -n "$_nvm_node[1]" ]] && PATH="$_nvm_node[1]/bin:$PATH"
unset _nvm_node _nvm_alias

nvm() {
    unfunction nvm
    local nvm_sh
    for nvm_sh in "$NVM_DIR/nvm.sh" /opt/homebrew/opt/nvm/nvm.sh; do
        [[ -s $nvm_sh ]] && { source $nvm_sh; nvm "$@"; return }
    done
    print -u2 "nvm: nvm.sh not found"
    return 127
}

source ~/.orbstack/shell/init.zsh 2>/dev/null || :
