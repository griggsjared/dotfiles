# Steps shared by every platform. Sourced by install.sh, which sets DOTFILES,
# PLATFORM and PROFILE and defines step and have.

DESKTOP_ONLY="ghostty"

run_installer() (
	local shell="$1" url="$2"
	shift 2
	script=$(mktemp "${TMPDIR:-/tmp}/dotfiles-install.XXXXXXXX") || exit 1
	trap 'rm -f "$script"' EXIT
	curl --proto '=https' --tlsv1.2 -fsSL -o "$script" "$url" || exit 1
	"$shell" "$script" "$@"
)

load_brew() {
	local brew_bin
	for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
		if [ -x "$brew_bin" ]; then
			eval "$("$brew_bin" shellenv)"
			return 0
		fi
	done
	return 1
}

install_homebrew() {
	step "Homebrew"
	if load_brew; then
		brew update
	else
		run_installer /bin/bash https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh || return 1
		load_brew || {
			echo "  ! Homebrew did not install"
			return 1
		}
	fi
}

linked_php() {
	brew info php 2>/dev/null | grep '\[Linked\]' | grep -oE '[0-9]+\.[0-9]+' | head -n1
}

install_brew_bundle() {
	step "Brewfile"
	local before after
	before=$(linked_php)
	brew bundle --file="$DOTFILES/Brewfile"
	# brew bundle can upgrade the unversioned php formula and relink the CLI
	# default to a newer minor; put back the one that was linked before.
	after=$(linked_php)
	if [ -n "$before" ] && [ -n "$after" ] && [ "$before" != "$after" ]; then
		echo "  restoring default PHP to $before (brew moved it to $after)"
		brew unlink php
		brew link --force --overwrite "php@$before"
	fi
}

install_go_tools() {
	step "Go tools (go-tools.txt)"
	if ! have go; then
		echo "  ! go missing, skipped"
		return
	fi
	local tool
	while IFS= read -r tool || [ -n "$tool" ]; do
		[[ -z "$tool" || "$tool" =~ ^# ]] && continue
		echo "  ${tool%@*}"
		go install "$tool" || echo "  ! failed: $tool"
	done <"$DOTFILES/go-tools.txt"
}

install_rust() {
	step "Rust (rust-toolchain.toml)"
	if have rustup; then
		rustup update
	else
		# zsh/.zsh/env.zsh already puts ~/.cargo/bin on PATH.
		run_installer sh https://sh.rustup.rs -y --no-modify-path
		export PATH="$HOME/.cargo/bin:$PATH"
	fi
	if ! have rustup; then
		echo "  ! rustup missing, skipped"
		return
	fi
	rustup default stable
	(cd "$DOTFILES" && rustup toolchain install)
}

install_node() {
	step "Node (.nvmrc) and npm globals (package.json)"
	export NVM_DIR="$HOME/.nvm"
	# The nvm installer refuses to run when NVM_DIR is set but missing.
	mkdir -p "$NVM_DIR"
	local nvm_release nvm_tag
	if nvm_release=$(curl --proto '=https' --tlsv1.2 -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest) &&
		nvm_tag=$(jq -er '.tag_name' <<<"$nvm_release") &&
		[[ $nvm_tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
		# PROFILE=/dev/null stops the installer appending to the stowed ~/.zshrc;
		# zsh/.zprofile loads nvm itself.
		PROFILE=/dev/null run_installer bash "https://raw.githubusercontent.com/nvm-sh/nvm/$nvm_tag/install.sh" ||
			echo "  ! failed to install nvm $nvm_tag"
	else
		echo "  ! could not determine the latest nvm release"
	fi
	if [ ! -s "$NVM_DIR/nvm.sh" ]; then
		echo "  ! nvm missing, skipped"
		return
	fi
	# nvm.sh reads unset variables.
	set +u
	. "$NVM_DIR/nvm.sh"
	nvm install "$(cat "$DOTFILES/.nvmrc")"
	nvm alias default "$(cat "$DOTFILES/.nvmrc")"
	nvm use default
	# nvm use replaces an existing nvm entry in place, which leaves Homebrew's
	# node ahead of it and sends the npm globals there.
	PATH="${NVM_BIN:+$NVM_BIN:}$PATH"
	set -u
	node -e '
		const p = require(process.argv[1]);
		const packages = Object.entries({...p.dependencies, ...p.devDependencies})
			.map(([name, version]) => `${name}@${version}`);
		if (packages.length) {
			require("child_process").execFileSync("npm", ["install", "-g", "--", ...packages], {stdio: "inherit"});
		}
	' "$DOTFILES/package.json"
}

install_composer_globals() {
	step "Composer globals (composer.json)"
	if ! have composer; then
		echo "  ! composer missing, skipped"
		return
	fi
	# Same home as zsh/.zsh/php.zsh; unset, Composer picks ~/.config/composer
	# whenever that exists.
	export COMPOSER_HOME="${COMPOSER_HOME:-$HOME/.composer}"
	mkdir -p "$COMPOSER_HOME"
	if [ "$PLATFORM" = macos ]; then
		cp "$DOTFILES/composer.json" "$COMPOSER_HOME/composer.json"
	else
		# Valet is macOS-only.
		php -r '
			$p = json_decode(file_get_contents($argv[1]), true);
			unset($p["require"]["laravel/valet"]);
			file_put_contents($argv[2], json_encode($p, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n");
		' "$DOTFILES/composer.json" "$COMPOSER_HOME/composer.json"
	fi
	composer global update --no-dev --optimize-autoloader
}

install_blood() {
	step "Blood"
	# zsh/.zsh/env.zsh already puts ~/.blood/bin on PATH.
	if [ -x "$HOME/.blood/bin/blood" ]; then
		"$HOME/.blood/bin/blood" update || echo "  ! failed to update Blood"
	else
		run_installer sh https://blood-lang.org/install.sh || echo "  ! failed to install Blood"
	fi
}

install_agents() {
	step "Claude Code and Pi-Bolt"
	if have claude; then
		claude update
	else
		run_installer bash https://claude.ai/install.sh
	fi
	if have pi-bolt; then
		PIBOLT_YES=1 pi-bolt update --all
	else
		# Pi packages come from ~/.pi/agent settings, so decline the installer's
		# optional OpenSec extensions.
		PIBOLT_YES=1 PIBOLT_EXTENSIONS=no run_installer sh https://pi-bolt.opensec.in/install.sh
	fi
}

stow_list() {
	local dir
	for dir in "$DOTFILES"/*/; do
		dir=$(basename "$dir")
		# Old notes folder; the loop's */ already skips .notes.
		case "$dir" in
		install | _notes) continue ;;
		esac
		case " $DESKTOP_ONLY " in
		*" $dir "*) [ "$PROFILE" = desktop ] || continue ;;
		esac
		echo "$dir"
	done
}

stow_packages() {
	step "stow"
	# Real directories here stop stow from linking all of ~/.local or ~/.config
	# into this repo, which would make every tool write its files into the repo.
	mkdir -p "$HOME/.local/bin" "$HOME/.config"
	local pkg
	# One package at a time: stow aborts the whole run on any conflict.
	for pkg in $(stow_list); do
		stow --restow --dir="$DOTFILES" --target="$HOME" "$pkg" ||
			echo "  ! $pkg not linked, see the conflicts above"
	done
}

check_drift() {
	step "Homebrew (Brewfile)"
	if load_brew; then
		brew bundle check --verbose --file="$DOTFILES/Brewfile"
		echo "Installed but not in the Brewfile (brew bundle cleanup --force removes them):"
		# Without a terminal on stdin it lists them instead of offering to remove them.
		brew bundle cleanup --file="$DOTFILES/Brewfile" </dev/null
	else
		echo "  ! Homebrew not installed"
	fi

	step "npm globals (package.json)"
	export NVM_DIR="$HOME/.nvm"
	if [ -s "$NVM_DIR/nvm.sh" ]; then
		set +u
		. "$NVM_DIR/nvm.sh"
		nvm use default >/dev/null
		# load_brew put Homebrew's node first, see install_node.
		PATH="${NVM_BIN:+$NVM_BIN:}$PATH"
		set -u
	fi
	if have node; then
		node -e '
			const p = require(process.argv[1]);
			const {execFileSync, spawnSync} = require("child_process");
			const declared = {...p.dependencies, ...p.devDependencies};
			const list = ["ls", "-g", "--depth=0", "--json"];
			const installed = JSON.parse(execFileSync("npm", list)).dependencies || {};
			for (const [name, version] of Object.entries(declared)) {
				if (!Object.hasOwn(installed, name)) {
					console.log("  missing: " + name);
				} else if (version !== "latest") {
					const result = spawnSync("npm", [...list, "--", `${name}@${version}`]);
					const status = result.error || result.signal ? null : result.status;
					if (status === 0) continue;
					// npm ls exits 1 for both an empty match and a CLI error.
					let tree;
					if (status === 1) {
						try { tree = JSON.parse(result.stdout); } catch {}
					}
					if (tree && typeof tree === "object" && !Array.isArray(tree) &&
						!tree.error && !tree.problems?.length && !Object.keys(tree.dependencies || {}).length) {
						console.log(`  ${name}: installed ${installed[name].version}, expected ${version}`);
					} else {
						console.log(`  ! could not verify ${name}@${version}`);
					}
				}
			}
			for (const name of Object.keys(installed)) {
				if (!Object.hasOwn(declared, name) && !["npm", "corepack"].includes(name)) {
					console.log("  not in package.json: " + name);
				}
			}
		' "$DOTFILES/package.json"
	else
		echo "  ! node not on PATH"
	fi

	step "Go tools (go-tools.txt)"
	if have go; then
		local gobin wanted tool name
		gobin="$(go env GOPATH)/bin"
		wanted=" "
		while IFS= read -r tool || [ -n "$tool" ]; do
			[[ -z "$tool" || "$tool" =~ ^# ]] && continue
			name=${tool%@*}
			name=${name##*/}
			wanted="$wanted$name "
			[ -x "$gobin/$name" ] || echo "  missing: $name"
		done <"$DOTFILES/go-tools.txt"
		for tool in "$gobin"/*; do
			[ -e "$tool" ] || continue
			case "$wanted" in *" ${tool##*/} "*) ;; *) echo "  not in go-tools.txt: ${tool##*/}" ;; esac
		done
	else
		echo "  ! go not on PATH"
	fi

	step "Blood"
	if [ -x "$HOME/.blood/bin/blood" ]; then
		"$HOME/.blood/bin/blood" update --check
		case $? in
		0) ;;
		1) echo "  update available: run ./install.sh" ;;
		*) echo "  ! could not check for Blood updates" ;;
		esac
	else
		echo "  ! blood missing: ~/.blood/bin/blood not found"
	fi

	step "Files in ~/.local/bin not linked from the dotfiles"
	local file target
	for file in "$HOME"/.local/bin/*; do
		[ -e "$file" ] || [ -L "$file" ] || continue
		target=$(readlink -f "$file")
		case "$target" in
		"$DOTFILES"/*) ;;
		"$file") echo "  ${file##*/}" ;;
		*) echo "  ${file##*/} -> $target" ;;
		esac
	done

	platform_check
}
