# Core ZSH initialization - plugins, completions, and external sources

# Set XDG config home
export XDG_CONFIG_HOME="$HOME/.config"

# Local bin, before fzf.zsh and the other files that look for tools there
export PATH=$HOME/.local/bin:$PATH

# ZSH autocomplete functions (must load BEFORE plugins)
if type brew &>/dev/null; then
    FPATH=$(brew --prefix)/share/zsh-completions:$FPATH

    # Fix homebrew share permissions to prevent "insecure directories" warning
    # Homebrew sometimes sets group write (775) which ZSH considers insecure
    [[ -d "$HOMEBREW_PREFIX/share" ]] && chmod 755 "$HOMEBREW_PREFIX/share" 2>/dev/null
fi

setopt completealiases

autoload -Uz compinit
# Full audit and dump rebuild only when the dump is missing or over a day old;
# the touch then records when the last full audit ran.
_zcompdump="${ZDOTDIR:-$HOME}/.zcompdump"
_zcompdump_old=("$_zcompdump"(N.mh+24))
if (( $#_zcompdump_old )); then
    compinit
    [[ -s $_zcompdump ]] && touch "$_zcompdump"
else
    compinit -C
fi
unset _zcompdump _zcompdump_old

# NVM bash completion
[ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ] && \. "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"

# ZSH plugins loading

# Autosuggestions
ZSH_AUTOSUGGEST_USE_ASYNC=1
ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=20

# Autocomplete
zstyle ':autocomplete:*' min-input 2
zstyle ':autocomplete:*' delay 0.1
zstyle ':autocomplete:*' max-lines 10

# Each plugin loads from the first of Homebrew, apt (/usr/share) or a manual
# clone in ~/.local/share that has it. Syntax highlighting must load last.
for plugin in \
    zsh-autosuggestions/zsh-autosuggestions.zsh \
    zsh-autocomplete/zsh-autocomplete.plugin.zsh \
    zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
    for dir in ${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/share} /usr/share "$HOME/.local/share"; do
        [[ -f "$dir/$plugin" ]] && { source "$dir/$plugin"; break }
    done
done
unset plugin dir
