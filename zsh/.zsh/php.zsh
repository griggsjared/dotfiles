# PHP development - Composer global bin and artisan completions

# One Composer home on every machine; unset, Composer picks ~/.config/composer
# whenever that exists, splitting auth and global packages across two places.
export COMPOSER_HOME=$HOME/.composer

# Composer global bin
if [ -d $HOME/.composer/vendor/bin ]; then
  export PATH=$PATH:$HOME/.composer/vendor/bin
fi

# Laravel CLI
if [ -d $HOME/.laravel/bin ]; then
  export PATH=$HOME/.laravel/bin:$PATH
fi

# Cached artisan completions (overrides stock _artisan from zsh-completions)
# Rebuilt only when composer.lock, console routes or commands change, or after a day,
# because booting artisan is what makes completion lag
_artisan () {
    [[ -f artisan ]] || return

    local cache_dir="/tmp/artisan_completions"
    local cache_file="$cache_dir/${PWD//\//%}"
    local stale=0 f
    local -a fresh=($cache_file(Nm-1))

    if (( ! $#fresh )); then
        stale=1
    else
        for f in composer.lock(N) routes/console.php(N) app/Console/Commands/**/*.php(N); do
            [[ $f -nt $cache_file ]] && { stale=1; break }
        done
    fi

    if (( stale )); then
        [[ -d "$cache_dir" ]] || mkdir -p "$cache_dir"
        php artisan list --raw --no-ansi 2>/dev/null | \
            awk '{ name = $1; gsub(/:/, "\\:", name); sub(/^[^ ]+ */, ""); print ($0 == "" ? name : name ":" $0) }' \
            > "$cache_file"
    fi

    local -a commands
    commands=("${(@f)$(<$cache_file)}")
    _describe 'commands' commands
}

compdef _artisan php artisan
compdef _artisan artisan
