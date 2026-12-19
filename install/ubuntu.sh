# Ubuntu, and distros that list ubuntu in ID_LIKE. apt provides what Homebrew
# needs, the login shell and system services; the Brewfile provides the rest,
# the same as on the Mac.

# build-essential, procps, curl, file and git are Homebrew's own requirements.
# zsh comes from apt so the login shell does not depend on Homebrew.
# clangd: Homebrew only ships it inside the full llvm formula.
# docker.io is Ubuntu's build of Docker Engine; the Mac uses OrbStack.
APT_PACKAGES="build-essential procps curl file git zsh clangd docker.io docker-compose-v2 docker-buildx"

platform_plan() {
	echo "  - apt install (sudo): $APT_PACKAGES"
	echo "  - install Rex from Superlogical's repository and start your Rex server at boot"
	echo "  - add $USER to the docker group and make zsh the login shell"
}

platform_prepare() {
	step "apt packages"
	# shellcheck disable=SC2086
	sudo apt-get update && sudo apt-get install -y $APT_PACKAGES || return 1

	step "Rex"
	if have rex; then
		echo "  installed; apt upgrades it"
	else
		# Adds Superlogical's apt repository, so apt upgrade keeps Rex current.
		sudo -k || return 1
		run_installer sh https://pkgs.superlogical.com/rex/install.sh
	fi
}

platform_finish() {
	step "Rex server"
	if ! have rex; then
		echo "  ! rex missing, skipped"
	elif systemctl --user is-enabled rex.socket >/dev/null 2>&1; then
		echo "  starts at boot"
	else
		rex server install
	fi

	step "Docker group and login shell"
	if id -nG "$USER" | grep -qw docker; then
		echo "  $USER is in the docker group"
	else
		sudo usermod -aG docker "$USER" &&
			echo "  added $USER to the docker group; log in again to use docker without sudo"
	fi
	if [ "$(getent passwd "$USER" | cut -d: -f7)" = /usr/bin/zsh ]; then
		echo "  login shell is zsh"
	else
		chsh -s /usr/bin/zsh
	fi
}

platform_check() {
	step "apt packages"
	local pkg
	for pkg in $APT_PACKAGES; do
		dpkg -s "$pkg" >/dev/null 2>&1 || echo "  missing: $pkg"
	done
	have rex || echo "  missing: rex"
}
