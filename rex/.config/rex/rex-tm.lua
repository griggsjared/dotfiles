local home = os.getenv("HOME")

-- tm's session list, so ~/.config/tm/config.yaml stays the single source.
local tm_config = home .. "/.config/tm/config.yaml"

local function expand(path)
	return (path:gsub("^~", home))
end

local function tm_entries()
	local sessions, smart = {}, {}
	local file = io.open(tm_config, "r")
	if not file then
		return sessions, smart
	end
	local section, current, in_aliases = nil, nil, false
	for line in file:lines() do
		local key, value = line:match("^%s*([%w_]+):%s*(.-)%s*$")
		local item = line:match("^%s*%-%s*(.-)%s*$")
		if key == "sessions" or key == "smart_directories" then
			section, current, in_aliases = key, nil, false
		elseif key and current then
			if key == "dir" then
				current.dir = expand(value)
			end
			if key == "name" then
				current.name = value
			end
			in_aliases = key == "aliases"
		elseif line:match("^%s*%-%s*$") and section == "sessions" then
			current = { aliases = {} }
			table.insert(sessions, current)
			in_aliases = false
		elseif item and item ~= "" and section == "smart_directories" then
			table.insert(smart, expand(item))
		elseif item and item ~= "" and current and in_aliases then
			table.insert(current.aliases, item)
		end
	end
	file:close()
	return sessions, smart
end

-- Rex for Mac bundles its CLI here; elsewhere, such as a Linux host running
-- this file for the iPhone app, rex is on PATH.
local REX_BIN = home
	.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
local bundled = io.open(REX_BIN, "r")
if bundled then
	bundled:close()
else
	REX_BIN = "rex"
end

-- Which picker tm opens: "ui" for Rex's own list, "tui" for the fzf
-- popup. The setting is tm's config file, and TM_PICKER overrides it, as tm's
-- own environment variables override its config.
local function picker()
	local env = os.getenv("TM_PICKER")
	if env and env ~= "" then
		return env:lower()
	end
	local file = io.open(tm_config, "r")
	if file then
		for line in file:lines() do
			local value = line:match("^picker:%s*(.-)%s*$")
			if value and value ~= "" then
				file:close()
				return value:lower()
			end
		end
		file:close()
	end
	return "ui"
end

-- Higher rank means the session needs you sooner; idle records are not worth showing.
-- Pickers only accept a fixed set of icon names, so the symbol goes in the text.
local STATE_RANK = { blocked = 4, error = 3, working = 2, done = 1 }
-- Nerd Font glyphs: nf-md-bell_ring, close, progress_clock, check,
-- as UTF-8 bytes because Rex's Lua 5.1 has no \u{} escape.
local STATE_SYMBOL = {
	blocked = "\243\176\130\158",
	error = "\243\176\133\150",
	working = "\243\176\166\150",
	done = "\243\176\132\172",
}

-- Done and error results count as seen once you switch to the session from here, so
-- they stop showing until the program reports again. Rex does not share the seen state
-- of its own tab indicators, and this resets when the config reloads.
local seen = {}

local function session_records(call, session_id)
	call("session.attach", { session_id = session_id })
	local view = call("session.view", { session_id = session_id })
	local found = {}
	for _, window in ipairs((view and view.windows) or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				local reply = call("com.superlogical.terminal.program_status", {
					session_id = session_id,
					block_id = block.block_id,
				})
				for _, record in ipairs((reply and reply.records) or {}) do
					table.insert(found, {
						key = block.block_id .. "/" .. (record.id or ""),
						record = record,
					})
				end
			end
		end
	end
	return found
end

local function mark_seen(call, session_id)
	for _, item in ipairs(session_records(call, session_id)) do
		if item.record.state == "done" or item.record.state == "error" then
			seen[item.key] = item.record.updated_at
		end
	end
end

-- Moves the session to the front of Rex's session order, so the picker lists
-- the most recently used running sessions first, as tm does.
local function bump_recent(call, session_id)
	local listed = call("session.list", {})
	local first = listed and listed.sessions and listed.sessions[1]
	if first and first.session_id ~= session_id then
		pcall(call, "session.move", { session_id = session_id, before_session_id = first.session_id })
	end
end

-- The most urgent unseen status any program in the session reports, such as "<check glyph> pi".
local function program_status(call, session_id)
	local best, best_rank = nil, 0
	for _, item in ipairs(session_records(call, session_id)) do
		local rank = STATE_RANK[item.record.state] or 0
		if rank > best_rank and seen[item.key] ~= item.record.updated_at then
			best, best_rank = item.record, rank
		end
	end
	if best then
		return STATE_SYMBOL[best.state] .. (best.effective_app and (" " .. best.effective_app) or "")
	end
end

-- Calls the local server, or the host given, through the CLI. rex.call and
-- rex.server depend on who ran the action: from a remote session rex.call goes
-- to that remote server, and an action run through `rex do` has no host list.
-- The CLI reaches both the same way from anywhere.
local function cli(host)
	return function(method, params)
		local argv = { REX_BIN, "api", "call", method, rex.json.encode(params) }
		-- An unreachable host otherwise holds the picker for the CLI's default 10s.
		if host then
			table.insert(argv, 2, "-S")
			table.insert(argv, 3, host)
			table.insert(argv, 4, "--timeout")
			table.insert(argv, 5, "5s")
		end
		local r, err = rex.exec(argv, {
			timeout = 10,
			env = { REX_BLOCK = false, REX_SESSION = false },
		})
		if r == nil then
			error(err, 0)
		end
		if not r.ok then
			local reason = r.timed_out and "timed out"
				or (r.stderr ~= "" and r.stderr)
				or ("exited " .. tostring(r.code))
			error("rex " .. method .. ": " .. reason, 0)
		end
		return r.stdout ~= "" and rex.json.decode(r.stdout) or nil
	end
end

-- One machine's rows: tm's sessions with their aliases, the directories under
-- its smart directories, and the sessions that are running anyway. local_call
-- reaches that machine's server. Returns the rows by id and the rows in display
-- order.
local function session_rows(local_call)
	local sessions, smart = tm_entries()
	local entries, candidates = {}, {}

	local home_label = "home"

	local function add(label, dir, aliases_text, session_id, icon)
		if not label or label == "" or entries[label] then
			return
		end
		entries[label] =
			{ label = label, dir = dir, session_id = session_id, names = { label:lower() } }
		table.insert(candidates, {
			id = label,
			title = (session_id and "• " or "") .. label .. (aliases_text or ""),
			subtitle = dir or "",
			icon = label:lower() == home_label and "person" or icon,
			detail = session_id and program_status(local_call, session_id) or nil,
			session_id = session_id,
			running = session_id ~= nil,
			index = #candidates + 1,
		})
	end

	local here, recent = {}, {}
	local listed = local_call("session.list", {})
	for position, session in ipairs((listed and listed.sessions) or {}) do
		here[session.label:lower()] = { id = session.session_id, label = session.label }
		recent[session.session_id] = position
	end

	local function local_id(label)
		local found = here[label:lower()]
		return found and found.id
	end

	for _, entry in ipairs(sessions) do
		if entry.name then
			local aliases_text = ""
			if #entry.aliases > 0 then
				aliases_text = " (" .. table.concat(entry.aliases, ", ") .. ")"
			end
			add(entry.name, entry.dir, aliases_text, local_id(entry.name), "star")
			local added = entries[entry.name]
			for _, alias in ipairs(entry.aliases) do
				table.insert(added.names, alias:lower())
			end
		end
	end
	for _, root in ipairs(smart) do
		local found = rex.exec({ "ls", "-1", root })
		for name in ((found and found.stdout) or ""):gmatch("[^\n]+") do
			add(name, root .. "/" .. name, nil, local_id(name), "folder")
		end
	end

	-- Sessions that are up but aren't bookmarked anywhere still deserve a row.
	for _, session in ipairs((listed and listed.sessions) or {}) do
		add(session.label, nil, nil, session.session_id, "terminal")
	end

	table.sort(candidates, function(a, b)
		if a.running ~= b.running then
			return a.running
		end
		local ra = recent[entries[a.id].session_id] or math.huge
		local rb = recent[entries[b.id].session_id] or math.huge
		if ra ~= rb then
			return ra < rb
		end
		return a.index < b.index
	end)

	return entries, candidates
end

-- A host's own list, from the tm_rows action in its copy of this file, so the
-- rows follow its tm config. A host without that action still lists its
-- running sessions, and is assumed to have fzf since it can't say.
local function host_rows(host)
	local call = cli(host)
	local ok, reply = pcall(call, "client.action", { action = "tm_rows" })
	local result = ok and reply and reply.result or {}
	local rows = result.rows or {}
	-- The CLI's error for a host it can't connect to, which isn't asked again. Any
	-- other failure, such as a host without tm_rows, falls back to session.list.
	local reached = ok or not tostring(reply):find("could not be reached", 1, true)
	if not ok and reached then
		local listed_ok, listed = pcall(call, "session.list", {})
		for _, session in ipairs((listed_ok and listed and listed.sessions) or {}) do
			table.insert(rows, {
				id = session.label,
				label = session.label,
				session_id = session.session_id,
				title = "• " .. session.label,
				subtitle = "",
				icon = "terminal",
				running = true,
			})
		end
	end
	local entries = {}
	for _, row in ipairs(rows) do
		-- tm_rows' status counts what was seen from the host's own picker, so this
		-- Mac asks again and counts what was seen from here.
		row.detail = nil
		if row.session_id then
			local status_ok, status = pcall(program_status, call, row.session_id)
			row.detail = status_ok and status or nil
		end
		entries[row.id] = {
			host = host,
			label = row.label,
			dir = row.dir,
			session_id = row.session_id,
			names = row.names or { row.label:lower() },
		}
	end
	return { entries = entries, candidates = rows, reached = reached, fzf = result.fzf ~= false }
end

-- The picker's list for one machine, this Mac when host is nil. This Mac's list
-- ends with a row per known host in connected (@host), or every known host when
-- connected is nil; a host's list ends with a row back to this Mac (@).
-- connected comes from the caller, which only knows it when the app ran the
-- action. Returns a table shaped like host_rows'.
local function machine_rows(host, local_call, connected)
	if host then
		local list = host_rows(host)
		table.insert(
			list.candidates,
			{ id = "@", title = "‹ This Mac", subtitle = "", icon = "server" }
		)
		return list
	end
	local entries, candidates = session_rows(local_call)
	local list = { entries = entries, candidates = candidates, reached = true, fzf = true }
	local wanted = {}
	for _, label in ipairs(connected or {}) do
		wanted[label] = true
	end
	for _, known in ipairs((cli()("hosts.list", {}) or {}).hosts or {}) do
		if not connected or wanted[known.label] then
			table.insert(list.candidates, {
				id = "@" .. known.label,
				title = "remote: " .. known.label .. " ›",
				subtitle = "",
				icon = "server",
			})
		end
	end
	return list
end

-- Drops the row for the session the picker was opened from, as tm leaves out
-- the tmux session you're attached to. session_host is nil for this Mac.
local function hide_current(list, session_id, session_host)
	local kept = {}
	for _, row in ipairs(list.candidates) do
		local entry = list.entries[row.id]
		if not (entry and entry.session_id == session_id and entry.host == session_host) then
			table.insert(kept, row)
		end
	end
	list.candidates = kept
	return list
end

-- The row a picker chose on a machine, host being nil for this Mac: a listed
-- row, or a name typed into the picker for a new session there.
local function resolve(entries, row_id, host)
	return entries[row_id] or { host = host, label = row_id, dir = not host and home or nil }
end

-- Opens a picked row on the app client client_id, from any picker. client_id
-- must be the app's own id; an action run with `rex -C … do` gets the CLI's.
-- A missing session is created on its machine, in the row's directory. A
-- session id only resolves on its own server, and the app has a different
-- client id on each, so a remote switch goes to the app's client on that host.
local function go_to(entry, client_id)
	if not client_id or client_id == "" then
		error("no client to switch", 0)
	end
	local call = cli(entry.host)
	local target = entry.session_id
	if not target then
		for _, session in ipairs((call("session.list", {}) or {}).sessions or {}) do
			if session.label:lower() == entry.label:lower() then
				target = session.session_id
			end
		end
	end
	if not target then
		local created = call("session.create", {
			label = entry.label,
			initial_windows = {
				{
					layout = {
						block = {
							flavor = "com.superlogical.terminal.shell",
							-- With no directory, the host starts the shell where it chooses.
							options = entry.dir and { cwd = entry.dir } or nil,
						},
					},
				},
			},
		})
		target = created and created.session_id
	end
	if not target then
		return
	end
	local clients = { client_id }
	if entry.host then
		local label = cli()("client.inspect", { client_id = client_id }).client.info.label
		clients = {}
		for _, c in ipairs(call("client.list", {}).clients or {}) do
			if c.info and c.info.kind == "app" and c.info.label == label then
				table.insert(clients, c.client_id)
			end
		end
		if #clients == 0 then
			error("no app client labelled " .. label .. " is connected to " .. entry.host, 0)
		end
	end
	for _, id in ipairs(clients) do
		call("client.perform", {
			client_id = id,
			action = "session.select",
			args = { session_id = target },
		})
	end
	-- Bookkeeping only, so it runs after the switch rather than delaying it.
	mark_seen(call, target)
	bump_recent(call, target)
end

local POPUP_LABEL = "tm-picker"

-- Shows host's rows (this Mac when nil) in fzf, in a floating terminal over
-- session_id on session_host, the way tmux's display-popup runs tm. The
-- terminal runs on session_host, so there it uses that machine's rex and calls
-- back to this Mac's tailnet address; with none, nothing opens and this returns
-- false. The script runs through the login shell, whose profile puts fzf and rex
-- on PATH. connected is passed on to tm_popup_select.
local function show_popup(session_id, session_host, host, candidates, client_id, connected)
	local back
	if session_host then
		local https = (cli()("server.status", {}).tailscale or {}).https
		back = https and https.state == "available" and https.url or nil
		if not back then
			return false
		end
	end
	-- fzf gets hidden id and session id columns, as tm's gets an id, and the
	-- rest as the line shown.
	local rows = {}
	for _, item in ipairs(candidates) do
		local text = item.title
		if item.subtitle ~= "" then
			text = text .. "  " .. item.subtitle
		end
		if item.detail then
			text = text .. "  " .. item.detail
		end
		table.insert(rows, item.id .. "\t" .. (item.session_id or "") .. "\t" .. text)
	end
	-- The flags and colours are FZF_DEFAULT_OPTS from ~/.zsh/fzf.zsh, which the
	-- tmux popup inherits, plus the arguments tm passes to fzf.
	local script = [[
client=$1 rows=$2 back=$3 host=$4 session=$5 session_host=$6 title=$7 servers=$8
[ -n "$title" ] && printf '\033]2;%s\007' "$title"
# Closes the popup once another pane or tab takes focus, so it can't be left
# covering a pane. Focus changes arrive as session_view_changed, which a
# script only hears while it runs, so this one lives as long as the popup.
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
out=$(printf '%s\n' "$rows" | fzf --exit-0 --print-query --expect=alt-enter \
	--delimiter='\t' --with-nth=3.. ${host:+--header="$host"} \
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
if [ -n "$sel" ]; then
	# Built with set -- because in zsh ${back:+-S "$back"} expands to one
	# "-S https://..." word, which rex reads as -S with a " https://..." value.
	if [ -n "$back" ]; then set -- -S "$back"; else set --; fi
	env -u REX_BLOCK -u REX_SESSION -u REX_CLIENT rex "$@" \
		do tm_popup_select name="$sel" target="$target" client_id="$client" host="$host" \
		session_id="$session" session_host="$session_host" ${servers:+servers="$servers"} ||
		{ printf '\nPress Enter to close'; read -r _; }
fi
]]
	-- A terminal with no title leaves the tab showing the window's name, so the
	-- popup borrows the title of the pane it covers.
	local title = ""
	pcall(function()
		local view = cli(session_host)("session.view", { session_id = session_id })
		for _, window in ipairs(view.windows or {}) do
			if window.window_id == view.active_window_id then
				title = cli(session_host)("com.superlogical.terminal.title", {
					session_id = session_id,
					block_id = window.focused_block_id,
				}).title or ""
			end
		end
	end)
	local command = {
		os.getenv("SHELL") or "sh",
		"-lc",
		script,
		"show_popup",
		client_id or "",
		table.concat(rows, "\n"),
		back or "",
		host or "",
		session_id,
		session_host or "",
		title,
	}
	-- Left out rather than empty, so tm_popup_select can tell "no hosts" from "not known".
	if connected then
		table.insert(command, table.concat(connected, "\n"))
	end
	-- rex.call creates no layer when the CLI runs tm_popup_select.
	cli(session_host)("session.new_layer", {
		session_id = session_id,
		-- Centred, and smaller than tmux's 60%×40%, since Rex's window is the whole screen.
		bounds = { 0.3, 0.35, 0.4, 0.3 },
		focus = true,
		layout = {
			block = {
				flavor = "com.superlogical.terminal.shell",
				label = POPUP_LABEL,
				options = {
					command = command,
				},
			},
		},
	})
	return true
end

rex.action({
	name = "tm",
	title = "tm",
	description = "Lists the focused session's machine: the sessions in its ~/.config/tm/config.yaml, the directories under its smart directories and every other running session. This Mac's list adds a row per host that opens its list; a host's list adds a row back to this Mac. A name that matches no row starts a new session on that machine. With a name argument, goes straight to the one session whose name or alias is exactly that or starts with it, and opens the picker when none or several match. client_id names the app client to switch when the CLI runs this, as rtm does. Run again while its popup is open, it closes the popup.",
	args = { name = "string?", client_id = "string?" },
	run = function(ctx, args)
		-- rex.call is faster, but from a remote session it reaches that server.
		local local_call = ctx.server and cli() or rex.call
		local host = ctx.server
		-- rtm runs this through the CLI, whose rex.servers() is not the app's connected hosts.
		local connected = (ctx.origin == "key" or ctx.origin == "palette") and rex.servers() or nil

		-- The shortcut closes a popup that is already open rather than stacking another.
		if not args.name then
			local session_call = ctx.server and cli(ctx.server) or rex.call
			local view = session_call("session.view", { session_id = ctx.session_id }) or {}
			for _, window in ipairs(view.windows or {}) do
				for _, layer in ipairs(window.layers or {}) do
					for _, block in ipairs(layer.blocks or {}) do
						if block.label == POPUP_LABEL then
							session_call(
								"block.close",
								{ session_id = ctx.session_id, block_id = block.block_id }
							)
							return
						end
					end
				end
			end
		end
		local list = hide_current(machine_rows(host, local_call, connected), ctx.session_id, ctx.server)
		if #list.candidates == 0 then
			return
		end

		-- Like tm: an exact name or alias wins, otherwise the one name or alias that starts with it.
		local function match_name(typed)
			typed = typed:lower()
			for _, exact in ipairs({ true, false }) do
				local found, count = nil, 0
				for id, entry in pairs(list.entries) do
					for _, name in ipairs(entry.names) do
						if (exact and name == typed) or (not exact and name:sub(1, #typed) == typed) then
							found, count = id, count + 1
							break
						end
					end
				end
				if count > 0 then
					return count == 1 and found or nil
				end
			end
		end

		local client_id = args.client_id or ctx.client_id
		local chosen = args.name and match_name(args.name)
		-- The iPhone, a host that can't be reached or has no fzf, and a host when this
		-- Mac has no tailnet address for the popup to call back to get Rex's picker.
		if not chosen and picker() == "tui" and list.reached and list.fzf then
			local client = local_call("client.inspect", { client_id = client_id }).client
			if
				client.info.platform ~= "ios"
				and show_popup(ctx.session_id, ctx.server, host, list.candidates, client_id, connected)
			then
				return
			end
		end
		while not chosen do
			chosen = rex.ui.pick({
				title = host
						and ("Pick a Session on " .. host .. (list.reached and "" or ", not reachable"))
					or "Pick a Session",
				placeholder = "Filter, or type a new session name",
				items = list.candidates,
				allow_other = true,
			})
			if type(chosen) == "table" then
				chosen = chosen.text:match("^%s*(.-)%s*$")
			end
			if not chosen or chosen == "" then
				return
			end
			local machine = chosen:match("^@([^/]*)$")
			if machine then
				host = machine ~= "" and machine or nil
				list = hide_current(machine_rows(host, local_call, connected), ctx.session_id, ctx.server)
				chosen = nil
			end
		end
		go_to(resolve(list.entries, chosen, host), client_id)
	end,
})

rex.action({
	name = "tm_default_session",
	title = "tm: Go to Previous Session",
	description = "Switches to the most recently used other session, falling back to a session named home in your home directory, created if none is running.",
	run = function(ctx)
		local listed = cli()("session.list", {}) or {}
		for _, session in ipairs(listed.sessions or {}) do
			if session.session_id ~= ctx.session_id then
				go_to({ label = session.label, session_id = session.session_id }, ctx.client_id)
				return
			end
		end
		go_to({ label = "home", dir = home }, ctx.client_id)
	end,
})

-- The second half of the popup: the CLI script hands back the row it chose,
-- since the action that opened the layer has already returned.
rex.action({
	name = "tm_popup_select",
	title = "tm: Go to a Session Row (popup)",
	description = "Opens the row with exactly this id from host's list (this Mac when empty), as picking it in tm would, and switches the client given by client_id. target, the row's running session id, switches to it without rebuilding the list. A machine's row reopens the popup on that machine's list, in session_id on session_host. servers, one host label per line, limits which hosts that list shows; without it, every known host shows. The popup picker calls it with the row you chose.",
	args = {
		name = "string",
		target = "string?",
		client_id = "string?",
		host = "string?",
		session_id = "string?",
		session_host = "string?",
		servers = "string?",
	},
	run = function(_, args)
		local host = args.host ~= "" and args.host or nil
		local connected
		if args.servers then
			connected = {}
			for label in args.servers:gmatch("[^\n]+") do
				table.insert(connected, label)
			end
		end
		local machine = args.name:match("^@([^/]*)$")
		if machine then
			host = machine ~= "" and machine or nil
			local session_host = args.session_host ~= "" and args.session_host or nil
			local list =
				hide_current(machine_rows(host, rex.call, connected), args.session_id, session_host)
			if not list.reached then
				error(machine .. " could not be reached", 0)
			end
			show_popup(args.session_id, session_host, host, list.candidates, args.client_id, connected)
			return
		end
		if args.target and args.target ~= "" then
			go_to({ host = host, label = args.name, session_id = args.target }, args.client_id)
			return
		end
		go_to(resolve(machine_rows(host, rex.call).entries, args.name, host), args.client_id)
	end,
})

rex.action({
	name = "tm_rows",
	title = "tm: List Session Rows",
	description = "Returns this machine's tm rows, with each row's label, directory and running session id, and whether fzf is installed, for a picker on another machine.",
	run = function()
		local entries, candidates = session_rows(rex.call)
		for _, row in ipairs(candidates) do
			local entry = entries[row.id]
			row.label, row.dir, row.session_id, row.names =
				entry.label, entry.dir, entry.session_id, entry.names
		end
		-- rex.exec has no login shell, and fzf is on the PATH a login shell sets.
		local fzf = rex.exec({ os.getenv("SHELL") or "sh", "-lc", "command -v fzf" })
		return { rows = candidates, fzf = fzf ~= nil and fzf.ok }
	end,
})
