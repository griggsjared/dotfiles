# AGENTS.md

This file provides guidance to AI coding agents when working with code in this repository.

It is also available as `CLAUDE.md` for compatibility with Claude Code.

## Critical: Editing Files in This Repo

**Always edit files in this repo's root directory, never through their symlinked system locations.**

This repo uses GNU `stow` to manage symlinks. Every config file here is symlinked into the home directory:

| Repo path | System location |
|-----------|----------------|
| `nvim/.config/nvim/` | `~/.config/nvim/` |
| `zsh/.zshrc` | `~/.zshrc` |
| `tmux/.tmux.conf` | `~/.tmux.conf` |
| `ghostty/.config/ghostty/` | `~/.config/ghostty/` |
| `claude/.claude/` | `~/.claude/` |
| `agents/.agents/` | `~/.agents/` |
| `agents/.pi/agent/AGENTS.md` | `~/.pi/agent/AGENTS.md` |
| `pi/.pi/agent/{settings.shared.json,prompts,themes}` | same names in `~/.pi/agent/` |
| `yazi/.config/yazi/` | `~/.config/yazi/` |

`agents/.claude/CLAUDE.md` and `agents/.claude/skills/` are also symlinked into `~/.claude/`.

If you open a file via its system path (e.g. `~/.config/nvim/init.lua`), you are editing the symlink target — which resolves back to this repo — but prefer to use the repo path explicitly so the source of truth is obvious.

## Stow Commands

```sh
stow zsh tmux    # Symlink these directories to ~/ (not `stow */`: install/ is not a package)
stow nvim        # Symlink only nvim config
stow -D nvim     # Remove nvim symlinks
stow -R nvim     # Re-stow (delete and re-create) nvim symlinks
```

Run `stow` from the repo root.

## Bootstrap

```sh
./install.sh     # Full environment setup on macOS or Ubuntu (idempotent)
./install.sh --check   # Report drift from the package lists
```

This installs platform packages (`install/<platform>.sh`), Homebrew packages (Brewfile, shared by macOS and Linux), Go tools (go-tools.txt), Rust toolchain (rust-toolchain.toml), NVM + Node, and Composer packages, then runs stow for the profile (`server` or `desktop`).

## Repository Structure

Each top-level directory except `install/` is a stow package mirroring the home directory. The main ones:

- `nvim/` — Neovim config (Lua), language-specific ftplugins
- `zsh/` — `.zshrc`, `.zprofile`, modular configs in `.zsh/`
- `tmux/` — `.tmux.conf`
- `ghostty/` — terminal emulator config + shaders/themes
- `agents/` — cross-tool agent config: AGENTS.md and skills, symlinked into `~/.claude/`, `~/.agents/`, and `~/.pi/agent/`
- `claude/` — Claude Code-specific config: commands, agents, statusline
- `pi/` — shared Pi settings, prompts, themes, and the `pi` wrapper. Put shared settings in `settings.shared.json`; the wrapper generates `~/.pi/agent/settings.json`
- `yazi/` — file manager theme/config
- `lazygit/`, `git/` — tool configs
