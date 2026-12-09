# Dotfiles

## Quick Start

```bash
git clone https://github.com/griggsjared/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./install.sh
```

## The Install Script
Run `./install.sh` to install or update packages and tools, then link the configs with stow.
It detects the platform (macOS, or a Linux distro with a matching `install/<id>.sh`), shows
what it will do, and asks before changing anything. It can be run at any time, on a new
machine or to bring an existing one up to date.

- `--profile server|desktop`: `desktop` (the macOS default) also links GUI app configs such
  as Ghostty and Zed; `server` (the Linux default) skips them.
- `--check`: report drift (packages missing from, or installed outside of, the lists below)
  without changing anything.
- `--yes`: skip the confirmation.

Homebrew installs the same `Brewfile` on macOS and Linux; Mac-only casks sit inside
`if OS.mac?`. On Ubuntu, apt only provides Homebrew's prerequisites, zsh, clangd and Docker
Engine (`install/ubuntu.sh`). Adding a distro means adding `install/<id>.sh` with the same
four functions.

### Package Management
The script uses standard configuration files for each ecosystem:

#### Homebrew (`Brewfile`)
```bash
# Install/update all packages from Brewfile
brew bundle

# Update Brewfile with currently installed packages
brew bundle dump --force

# Check what would be installed
brew bundle check
```

#### Go Tools (`go-tools.txt`)
Lists Go packages to install globally:
```bash
# Install manually
cat go-tools.txt | xargs -I {} go install {}
```

#### Node.js (`.nvmrc` + `package.json`)
- `.nvmrc`: Specifies Node.js version
- `package.json`: Global npm packages
```bash
# Install manually
nvm install && nvm use
npm install -g $(node -p "Object.keys(require('./package.json').devDependencies).join(' ')")
```

#### Rust (`rust-toolchain.toml`)
Configures Rust toolchain and components:
```bash
# Install manually
rustup show  # Reads rust-toolchain.toml automatically
```

#### Composer (`composer.json`)
Global PHP packages (like Laravel Valet):
```bash
# Install manually
composer global install
```


## Config Usage

### Install all configs
`./install.sh` links every package for the current profile. `stow */` also works, but it
would link the scripts in `install/` into your home directory, so name the packages instead.

### Install specific configs
```bash
stow nvim zsh tmux
```

### Remove configs
```bash
stow -D nvim
```

## Config Structure

Each directory contains configs for a specific application. GNU stow creates symlinks from these directories to your home directory.

Example: `nvim/.config/nvim/` → `~/.config/nvim/`

## Troubleshooting

If stow fails due to existing files, either:
1. Remove conflicting files manually
2. Use `stow --adopt` to adopt existing files
3. Use `stow --override='.*'` to force overwrite
