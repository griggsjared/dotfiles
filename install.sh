#!/bin/bash

# Sets up this machine from the dotfiles: platform packages, Homebrew and the
# Brewfile, language toolchains, then stow. Re-running upgrades in place.
#
#   ./install.sh                     detect the platform, show the plan, ask, install
#   ./install.sh --yes               skip the confirmation
#   ./install.sh --check             report drift from the package lists, change nothing
#   ./install.sh --profile desktop   override the profile (macOS: desktop, Linux: server)

set -u

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES" || exit 1
# The Claude Code and Pi-Bolt installers link into ~/.local/bin and append to
# ~/.zshrc when it is not on PATH, which on a fresh machine is a file stow
# then refuses to replace.
export PATH="$HOME/.local/bin:$PATH"

YES=0
CHECK=0
PROFILE=""
while [ $# -gt 0 ]; do
	case "$1" in
	-y | --yes) YES=1 ;;
	--check) CHECK=1 ;;
	--profile)
		PROFILE="${2:-}"
		shift
		;;
	-h | --help)
		sed -n '6,9p' "$0"
		exit 0
		;;
	*)
		echo "Unknown option: $1"
		exit 1
		;;
	esac
	shift
done

step() { printf '\n== %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# Each platform is a file in install/. A Linux distro without its own file
# falls back to the first ID_LIKE entry that has one, so Pop!_OS (ID_LIKE
# "ubuntu debian") runs install/ubuntu.sh.
PLATFORM=""
case "$(uname -s)" in
Darwin)
	PLATFORM=macos
	PLATFORM_NAME="macOS $(sw_vers -productVersion)"
	;;
Linux)
	PLATFORM_NAME="$(. /etc/os-release && echo "${PRETTY_NAME:-$ID}")"
	for id in $(. /etc/os-release && echo "$ID ${ID_LIKE:-}"); do
		if [ -f "install/$id.sh" ]; then
			PLATFORM=$id
			break
		fi
	done
	;;
esac
if [ -z "$PLATFORM" ]; then
	echo "Unsupported platform: ${PLATFORM_NAME:-$(uname -s)}. Add install/<os-release ID>.sh for it."
	exit 1
fi

[ -z "$PROFILE" ] && { [ "$PLATFORM" = macos ] && PROFILE=desktop || PROFILE=server; }
case "$PROFILE" in
server | desktop) ;;
*)
	echo "Unknown profile: $PROFILE (use server or desktop)"
	exit 1
	;;
esac

. "install/$PLATFORM.sh"
. install/common.sh

echo "Platform: $PLATFORM_NAME ($(uname -m)), using install/$PLATFORM.sh"
echo "Profile:  $PROFILE"

if [ "$CHECK" = 1 ]; then
	check_drift
	exit 0
fi

echo
echo "This will:"
platform_plan
echo "  - install or update Homebrew and everything in the Brewfile"
echo "  - install Go tools, Rust, Node with npm globals, and Composer globals"
echo "  - install or update Claude Code and Pi-Bolt"
echo "  - link configs with stow: $(stow_list | tr '\n' ' ')"
if [ "$YES" = 0 ]; then
	printf '\nContinue? [y/N] '
	read -r reply
	case "$reply" in
	[yY]*) ;;
	*)
		echo "Nothing changed."
		exit 0
		;;
	esac
fi

# sudo forgets the password after 5 minutes, sooner than brew bundle takes, so
# this asks once now and renews it until the script exits.
sudo -v || exit 1
while kill -0 "$$" 2>/dev/null; do
	sudo -n -v 2>/dev/null
	sleep 60
done &

platform_prepare || exit 1
install_homebrew || exit 1
install_brew_bundle
install_go_tools
install_rust
install_node
install_composer_globals
install_agents
platform_finish
stow_packages

step "Done"
echo "Open a new shell (exec zsh -l) so PATH picks up new tools."
echo "Run ./install.sh --check any time to see what has drifted from the package lists."
