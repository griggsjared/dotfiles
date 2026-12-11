local home = os.getenv("HOME")
local REX_BIN = require("rex-bin")

-- tmux (~/.tmux.conf)
-- cmd+k stays Rex's session picker; ctrl+a>o opens tm's.
rex.bind("ctrl+a>o", "tm")
rex.bind("ctrl+a>m", "client.palette.toggle")
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
rex.bind("ctrl+a>t", "client.tab.new")
rex.bind("ctrl+a>c", "client.tab.close")
rex.bind("ctrl+a>n", "client.tab.next")
rex.bind("ctrl+a>p", "client.tab.previous")
for i = 1, 9 do
	rex.bind("ctrl+a>" .. i, "client.tab.goto", { index = i })
	rex.bind("cmd+" .. i, "tab_goto_and_cycle_border", { index = i })
end
rex.bind("ctrl+tab", "tab_next_and_cycle_border")
rex.bind("shift+cmd+]", "tab_next_and_cycle_border")
rex.bind("ctrl+shift+tab", "tab_previous_and_cycle_border")
rex.bind("shift+cmd+[", "tab_previous_and_cycle_border")
rex.bind("ctrl+a>v", "pane.split", { direction = "right" })
rex.bind("ctrl+a>s", "pane.split", { direction = "down" })
rex.bind("ctrl+a>shift+s", "tm_split_full", { direction = "down" })
rex.bind("ctrl+a>shift+v", "tm_split_full", { direction = "right" })
rex.bind("ctrl+a>x", "tm_kill_pane")
rex.bind("ctrl+a>d", "tm_default_session") -- Tmux's detach: go to the previous session, leaving this one running
rex.bind("ctrl+a>left", "focus_and_cycle_border", { direction = "left" })
rex.bind("ctrl+a>right", "focus_and_cycle_border", { direction = "right" })
rex.bind("ctrl+a>up", "focus_and_cycle_border", { direction = "up" })
rex.bind("ctrl+a>down", "focus_and_cycle_border", { direction = "down" })
rex.bind("alt+cmd+left", "focus_and_cycle_border", { direction = "left" })
rex.bind("alt+cmd+right", "focus_and_cycle_border", { direction = "right" })
rex.bind("alt+cmd+up", "focus_and_cycle_border", { direction = "up" })
rex.bind("alt+cmd+down", "focus_and_cycle_border", { direction = "down" })
rex.bind("cmd+]", "focus_next_and_cycle_border")
rex.bind("cmd+[", "focus_previous_and_cycle_border")
rex.bind("ctrl+a>a", "tm_focus_next_pane")
rex.bind("ctrl+a>shift+left", "pane.move.left")
rex.bind("ctrl+a>shift+right", "pane.move.right")
rex.bind("ctrl+a>shift+up", "pane.move.up")
rex.bind("ctrl+a>shift+down", "pane.move.down")
rex.bind("ctrl+a>shift+[", "tm_swap_previous_pane")
rex.bind("ctrl+a>[", "tm_swap_previous_pane")
rex.bind("ctrl+a>shift+]", "tm_swap_next_pane")
rex.bind("ctrl+a>]", "tm_swap_next_pane")
rex.bind("ctrl+a>z", "pane.zoom")
rex.bind("ctrl+a>=", "pane.balance")
rex.bind("ctrl+a>alt+left", "tm_resize_pane", { direction = "left" })
rex.bind("ctrl+a>alt+right", "tm_resize_pane", { direction = "right" })
rex.bind("ctrl+a>alt+up", "tm_resize_pane", { direction = "up" })
rex.bind("ctrl+a>alt+down", "tm_resize_pane", { direction = "down" })
rex.bind("ctrl+a>r", "client.config.reload")

-- tm's session list, so ~/.config/tm/config.yaml stays the single source.
local tm_config_path = home .. "/.config/tm/config.yaml"
-- Every program status on this machine, kept by the watcher in name_session.lua.
local status_cache_path = (os.getenv("XDG_STATE_HOME") or (home .. "/.local/state"))
	.. "/rex-tm/program_status.json"
local popup_script_path = home .. "/.config/rex/tm-popup.sh"

-- Reads shared within one action, so one picker reads the config file and
-- status cache once. Any action that lists rows or switches sessions must start
-- with memo = {}, or it reuses an earlier action's reads.
local memo = {}

local function expand(path)
	return (path:gsub("^~", home))
end

-- tm's sessions, smart directories, and picker setting, read in one pass.
local function tm_config()
	if memo.config then
		return memo.config
	end
	local config = { sessions = {}, smart = {} }
	memo.config = config
	local file = io.open(tm_config_path, "r")
	if not file then
		return config
	end
	local section, current, in_aliases = nil, nil, false
	for line in file:lines() do
		local key, value = line:match("^%s*([%w_]+):%s*(.-)%s*$")
		local item = line:match("^%s*%-%s*(.-)%s*$")
		local picker_value = line:match("^picker:%s*(.-)%s*$")
		if picker_value and picker_value ~= "" then
			config.picker = picker_value:lower()
		end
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
			table.insert(config.sessions, current)
			in_aliases = false
		elseif item and item ~= "" and section == "smart_directories" then
			table.insert(config.smart, expand(item))
		elseif item and item ~= "" and current and in_aliases then
			table.insert(current.aliases, item)
		end
	end
	file:close()
	return config
end

-- Which picker tm opens: "ui" for Rex's own list, "tui" for the fzf
-- popup. The setting is tm's config file, and TM_PICKER overrides it, as tm's
-- own environment variables override its config.
local function picker()
	local env = os.getenv("TM_PICKER")
	if env and env ~= "" then
		return env:lower()
	end
	return tm_config().picker or "ui"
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

-- The watcher's statuses by session, or false when the cache is missing or the
-- watcher has stopped refreshing it, which it does at least every 30 seconds.
local function status_cache()
	if memo.status == nil then
		memo.status = false
		local file = io.open(status_cache_path, "r")
		if file then
			local ok, cache = pcall(rex.json.decode, file:read("*a"))
			file:close()
			if ok and type(cache) == "table" and os.time() - (tonumber(cache.heartbeat) or 0) <= 90 then
				memo.status = cache.sessions or {}
			end
		end
	end
	return memo.status
end

-- The session's program status records, as a list of
-- { key = "<block id>/<record id>", record }. is_local
-- means call reaches this machine, whose watcher's cache can answer instead.
local function session_records(call, session_id, is_local)
	local cache = is_local and status_cache()
	if cache then
		local found = {}
		for key, record in pairs(cache[session_id] or {}) do
			table.insert(found, { key = key, record = record })
		end
		return found
	end
	-- Viewing a session needs an attachment, and attaching returns the view.
	local attached = call("session.attach", { session_id = session_id })
	local view = attached and attached.view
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

local function mark_seen(records)
	for _, item in ipairs(records) do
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

-- The most urgent unseen status among records, such as "<check glyph> pi".
local function best_status(records)
	local best, best_rank = nil, 0
	for _, item in ipairs(records) do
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
	local config = tm_config()
	local entries, candidates = {}, {}

	local home_label = "home"

	local function add(label, dir, aliases_text, session_id, icon)
		if not label or label == "" or entries[label] then
			return
		end
		local records = session_id and session_records(local_call, session_id, true) or nil
		entries[label] = {
			label = label,
			dir = dir,
			session_id = session_id,
			names = { label:lower() },
			records = records,
		}
		table.insert(candidates, {
			id = label,
			title = (session_id and "• " or "") .. label .. (aliases_text or ""),
			subtitle = dir or "",
			icon = label:lower() == home_label and "person" or icon,
			detail = records and best_status(records) or nil,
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

	for _, entry in ipairs(config.sessions) do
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
	for _, root in ipairs(config.smart) do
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
		-- The records stay out of the row, which goes to the picker as is.
		local records = row.records
		row.records = nil
		-- The host's own detail counts what was seen from its picker; this
		-- machine counts what was seen from here.
		row.detail = records and best_status(records) or nil
		entries[row.id] = {
			host = host,
			label = row.label,
			dir = row.dir,
			session_id = row.session_id,
			names = row.names or { row.label:lower() },
			records = records,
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
	-- The picker's records are what you were shown, so those are what you saw.
	local records = entry.session_id == target and entry.records
		or session_records(call, target, not entry.host)
	mark_seen(records)
	bump_recent(call, target)
end

-- Focus history knows the exact pane, but only for presses in the app: the CLI
-- keeps its own history, and a remote session's history lives on that server.
local function go_to_previous(ctx)
	if not ctx.server and (ctx.origin == "key" or ctx.origin == "palette") then
		local back = rex.call("focus_history.reverse", { not_session_id = ctx.session_id })
		if back and back.reversed and back.session_id then
			go_to({ session_id = back.session_id }, ctx.client_id)
			return
		end
	end
	local listed = cli()("session.list", {}) or {}
	for _, session in ipairs(listed.sessions or {}) do
		if session.session_id ~= ctx.session_id then
			go_to({ label = session.label, session_id = session.session_id }, ctx.client_id)
			return
		end
	end
	go_to({ label = "home", dir = home }, ctx.client_id)
end

local POPUP_LABEL = "tm-picker"

-- Shows host's rows (this Mac when nil) in fzf, in a floating terminal over
-- session_id on session_host, the way tmux's display-popup runs tm. The
-- terminal runs on session_host, so there it uses that machine's rex and calls
-- back to this Mac's tailnet address; with none, nothing opens and this returns
-- false. connected is passed on to tm_popup_select.
local function show_popup(session_id, session_host, host, candidates, client_id, connected)
	local back
	if session_host then
		local https = (cli()("server.status", {}).tailscale or {}).https
		back = https and https.state == "available" and https.url or nil
		if not back then
			return false
		end
	end
	local file = io.open(popup_script_path, "r")
	if not file then
		error("missing " .. popup_script_path, 0)
	end
	local script = file:read("*a")
	file:close()
	-- fzf gets hidden id and session id columns, and the rest as the line shown.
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
	-- A block's command runs with the login shell's environment, so fzf and rex are on PATH.
	local command = {
		"sh",
		"-c",
		script,
		"tm-popup",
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
		memo = {}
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
	description = "Switches to where you were before, falling back to the most recently used other session, then to a session named home in your home directory, created if none is running.",
	run = function(ctx)
		memo = {}
		go_to_previous(ctx)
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
		memo = {}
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
	description = "Returns this machine's tm rows, with each row's label, directory, running session id and program status records, and whether fzf is installed, for a picker on another machine.",
	run = function()
		memo = {}
		local entries, candidates = session_rows(rex.call)
		for _, row in ipairs(candidates) do
			local entry = entries[row.id]
			row.label, row.dir, row.session_id, row.names, row.records =
				entry.label, entry.dir, entry.session_id, entry.names, entry.records
		end
		-- rex.exec has no login shell, and fzf is on the PATH a login shell sets.
		local fzf = rex.exec({ os.getenv("SHELL") or "sh", "-lc", "command -v fzf" })
		return { rows = candidates, fzf = fzf ~= nil and fzf.ok }
	end,
})

-- pane.close refuses the last pane in a tab. This follows tmux's kill-pane, and
-- lands on the previous session, where tmux would detach.
rex.action({
	name = "tm_kill_pane",
	title = "tm: Kill Pane",
	description = "Closes the focused pane, its tab if it was the last pane, and its session if it was the last tab, landing on the previous session, or a new home session if there is none.",
	run = function(ctx)
		memo = {}
		-- The app closes panes and tabs itself; closing them from here leaves it
		-- reporting that the session is gone. A session is only destroyed here once
		-- the app has left it for another session.
		local view = rex.call("session.view", { session_id = ctx.session_id })
		local windows = view.windows or {}
		for _, window in ipairs(windows) do
			local count, mine = 0, false
			for _, layer in ipairs(window.layers or {}) do
				for _, block in ipairs(layer.blocks or {}) do
					count = count + 1
					mine = mine or block.block_id == ctx.block_id
				end
			end
			if mine and count == 1 then
				if #windows > 1 then
					rex.client.queue("client.tab.close")
					return
				end
				-- Closing home itself gets a fresh home rather than landing back on this one.
				local was_home = (view.label or ""):lower() == "home"
				if was_home then
					rex.call("session.set_label", { session_id = ctx.session_id, label = "closing" })
				end
				local ok, err = pcall(go_to_previous, ctx)
				if ok then
					ok, err = rex.call("session.destroy", { session_id = ctx.session_id })
				end
				if not ok then
					if was_home then
						rex.call("session.set_label", { session_id = ctx.session_id, label = view.label })
					end
					error(tostring(err), 0)
				end
				return
			end
		end
		rex.client.queue("pane.close")
	end,
})

-- Queue the step here so the client performs it itself, silently, and omit
-- the value to advance to the next color. Asking the client to perform the
-- setting from a script works too, but shows a notification on every swap.
local function cycle_border()
	rex.client.queue("client.setting.interface.active_panes.active_border_color")
end

-- An action that steps the pane border color, then has the client perform
-- client_action with the action's arguments.
local function cycling_action(spec, client_action)
	spec.run = function(_, args)
		cycle_border()
		rex.client.queue(client_action, next(args) and args or nil)
	end
	rex.action(spec)
end

-- pane.focus only takes a direction; this follows tmux's select-pane -t :.+
rex.action({
	name = "tm_focus_next_pane",
	title = "tm: Focus Next Pane",
	description = "Moves focus to the next pane in the tab, wrapping from the last to the first, and steps the pane border color.",
	run = function(ctx)
		cycle_border()
		rex.call("session.focus_next_pane", { session_id = ctx.session_id, wrap = true })
	end,
})

cycling_action({
	name = "focus_and_cycle_border",
	title = "Focus Pane and Cycle Border Color",
	description = "Moves focus in a direction and steps the pane border color to the next choice.",
	args = { direction = "string" },
}, "pane.focus")

cycling_action({
	name = "focus_next_and_cycle_border",
	title = "Focus Next Pane and Cycle Border Color",
	description = "Moves focus to the next pane and steps the pane border color to the next choice.",
}, "pane.focus_next")

cycling_action({
	name = "focus_previous_and_cycle_border",
	title = "Focus Previous Pane and Cycle Border Color",
	description = "Moves focus to the previous pane and steps the pane border color to the next choice.",
}, "pane.focus_previous")

cycling_action({
	name = "tab_next_and_cycle_border",
	title = "Next Tab and Cycle Border Color",
	description = "Shows the next tab and steps the pane border color to the next choice.",
}, "client.tab.next")

cycling_action({
	name = "tab_previous_and_cycle_border",
	title = "Previous Tab and Cycle Border Color",
	description = "Shows the previous tab and steps the pane border color to the next choice.",
}, "client.tab.previous")

cycling_action({
	name = "tab_goto_and_cycle_border",
	title = "Go to Tab and Cycle Border Color",
	description = "Shows the numbered tab and steps the pane border color to the next choice.",
	args = { index = "number" },
}, "client.tab.goto")

-- tmux's swap-pane -t '{previous}' and '{next}': swaps the focused pane with the
-- one offset places away in layout order in its tab, wrapping around the ends.
-- session.swap_blocks keeps focus on the focused pane as it follows it.
local function swap_with(ctx, offset)
	if not ctx.block_id then
		return
	end
	local view = rex.call("session.view", { session_id = ctx.session_id })
	for _, window in ipairs(view.windows or {}) do
		local blocks = {}
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				table.insert(blocks, block.block_id)
			end
		end
		for i, block_id in ipairs(blocks) do
			if block_id == ctx.block_id and #blocks > 1 then
				rex.call("session.swap_blocks", {
					session_id = ctx.session_id,
					block_id = ctx.block_id,
					other_block_id = blocks[(i - 1 + offset) % #blocks + 1],
				})
				return
			end
		end
	end
end

rex.action({
	name = "tm_swap_previous_pane",
	title = "tm: Swap Pane With Previous",
	description = "Swaps the focused pane with the previous pane in layout order in its tab, wrapping from the first pane to the last.",
	run = function(ctx)
		swap_with(ctx, -1)
	end,
})

rex.action({
	name = "tm_swap_next_pane",
	title = "tm: Swap Pane With Next",
	description = "Swaps the focused pane with the next pane in layout order in its tab, wrapping from the last pane to the first.",
	run = function(ctx)
		swap_with(ctx, 1)
	end,
})

-- pane.split only splits the focused pane; this follows tmux's split-window -f.
-- Anchoring the layer's top split puts the old layout on one side and the new
-- pane on the other, spanning the whole tab.
rex.action({
	name = "tm_split_full",
	title = "tm: Split Full Width or Height",
	description = "Opens a pane below or to the right of every pane in the tab, in the focused pane's directory.",
	args = { direction = "string" },
	run = function(ctx, args)
		local view = rex.call("session.view", { session_id = ctx.session_id })
		local layer
		for _, window in ipairs(view.windows or {}) do
			for _, candidate in ipairs(window.layers or {}) do
				for _, block in ipairs(candidate.blocks or {}) do
					if block.block_id == ctx.block_id then
						layer = candidate
					end
				end
			end
		end
		local top = layer and layer.layout and layer.layout.split
		-- pwd is empty until the shell reports it, so fall back to the running program's.
		local terminal = "com.superlogical.terminal"
		local cwd = (rex.block.call(terminal, "pwd", { block_id = ctx.block_id }) or {}).pwd
		if not cwd or cwd == "" then
			local process = rex.block.call(terminal, "process", { block_id = ctx.block_id }) or {}
			cwd = process.foreground and process.foreground.cwd
		end
		rex.call("session.new_split", {
			session_id = ctx.session_id,
			anchor_id = top and top.split_id or ctx.block_id,
			direction = args.direction == "right" and "horizontal" or "vertical",
			side = "after",
			focus = true,
			layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell",
				options = { cwd = cwd },
			}),
		})
	end,
})

-- tmux's bind -r: holding the key after the prefix keeps resizing.
rex.action({
	name = "tm_resize_pane",
	title = "tm: Resize Pane",
	description = "Resizes the focused pane by one cell; holding the key keeps resizing.",
	args = { direction = "string" },
	repeats = true,
	run = function(_, args)
		rex.client.queue("pane.resize", { amount = 1, direction = args.direction })
	end,
})
