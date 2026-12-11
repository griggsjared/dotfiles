#!/bin/sh
# The tm picker's fzf popup. show_popup in rex-tm.lua sends this file's text,
# not its path, so it also runs on a host whose dotfiles are behind or whose
# home directory differs.
#
# Arguments: client rows back host session session_host title [servers].

client=$1 rows=$2 back=$3 host=$4 session=$5 session_host=$6 title=$7
servers_arg=
if [ $# -ge 8 ]; then
	servers_arg="servers=$8"
fi

[ -n "$title" ] && printf '\033]2;%s\007' "$title"

# Closes the popup once another pane or tab takes focus, so it can't be left
# covering a pane. Focus changes arrive as session_view_changed, which a
# script only hears while it runs, so this one lives as long as the popup.
# shellcheck disable=SC2016 # Lua, not shell
rex do -s "$session" -e '
rex.on("session_view_changed", function()
	local view = rex.call("session.view", { session_id = rex.session_id })
	if not view then rex.stop(0) end
	for _, window in ipairs(view.windows or {}) do
		if window.window_id == view.active_window_id and window.focused_block_id ~= rex.args.popup then
			rex.call("block.close", { session_id = rex.session_id, block_id = rex.args.popup })
			rex.stop(0)
		end
	end
end)' popup="$REX_BLOCK" >/dev/null 2>&1 &
trap 'kill $! 2>/dev/null' EXIT

if ! command -v fzf >/dev/null; then
	printf 'fzf is not installed on this machine\nPress Enter to close'
	read -r _
	exit 0
fi

# The flags and colours are FZF_DEFAULT_OPTS from ~/.zsh/fzf.zsh, which the
# tmux popup inherits, plus the arguments tm passes to fzf.
out=$(printf '%s\n' "$rows" | fzf --exit-0 --print-query --expect=alt-enter \
	--delimiter='\t' --with-nth=3.. ${host:+"--header=$host"} \
	--color=bg:-1,bg+:-1,preview-bg:-1,input-bg:-1,header-bg:-1 \
	--color=fg:white,hl:yellow --color=fg+:white,hl+:yellow \
	--color=info:cyan,prompt:magenta,pointer:red \
	--color=marker:green,spinner:yellow,header:cyan \
	--color=border:white,label:white,query:white \
	--gutter=' ' --reverse --height=~100%)
# 130 is Esc or ctrl-c. alt-enter, or Enter with no matching row, opens the
# session named what you typed, creating it if needed, as Rex's picker does.
# The layer closes when this script ends, so a failure waits to be read.
[ $? -eq 130 ] && exit 0
query=$(printf '%s\n' "$out" | sed -n 1p)
sel=$(printf '%s\n' "$out" | sed -n 3p | cut -f1)
target=$(printf '%s\n' "$out" | sed -n 3p | cut -f2)
if [ "$(printf '%s\n' "$out" | sed -n 2p)" = alt-enter ] || [ -z "$sel" ]; then
	sel=$query target=
fi
[ -z "$sel" ] && exit 0

set -- do tm_popup_select name="$sel" target="$target" client_id="$client" host="$host" \
	session_id="$session" session_host="$session_host"
if [ -n "$servers_arg" ]; then
	set -- "$@" "$servers_arg"
fi
if [ -n "$back" ]; then
	set -- -S "$back" "$@"
fi
env -u REX_BLOCK -u REX_SESSION -u REX_CLIENT rex "$@" ||
	{
		printf '\nPress Enter to close'
		read -r _
	}
