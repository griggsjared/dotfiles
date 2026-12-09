# macOS: the Brewfile covers everything, including GUI apps (casks) and
# OrbStack for Docker.

platform_plan() {
	echo "  - set OrbStack's accent color and set up Laravel Valet"
}

platform_prepare() {
	:
}

platform_finish() {
	# OrbStack has no color setting; a per-app accent color overrides its pink
	# while the system accent stays on Multicolor. 4 = blue.
	step "OrbStack accent color"
	defaults write dev.kdrag0n.MacVirt AppleAccentColor -int 4

	step "Valet"
	export PATH="${COMPOSER_HOME:-$HOME/.composer}/vendor/bin:$PATH"
	if ! have valet; then
		echo "  ! valet missing, run ./install.sh again after Composer works"
	elif valet status >/dev/null 2>&1; then
		echo "  already set up"
	else
		valet install
	fi
}

platform_check() {
	:
}
