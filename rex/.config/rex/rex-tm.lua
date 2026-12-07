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

local REX_BIN = home
	.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

-- Which picker pick_session opens: "ui" for Rex's own list, "tui" for the fzf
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
local STATE_SYMBOL = { blocked = "🔔", error = "❌", working = "⏳", done = "✅" }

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

-- The most urgent unseen status any program in the session reports, such as "✅ pi".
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
		if host then
			table.insert(argv, 2, host)
			table.insert(argv, 2, "-S")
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

-- The rows both pickers show: tm's sessions with their aliases, the
-- directories under its smart directories, the sessions that are running
-- anyway, and the sessions on the other hosts in this file. Returns the rows
-- by id and the rows in display order.
local function session_rows(local_call)
	local sessions, smart = tm_entries()
	local entries, candidates = {}, {}

	local home_label = "home"

	local function add(label, dir, extra, host, session_id, icon)
		if not label or label == "" then
			return
		end
		local id = host and (host .. "/" .. label) or label
		if entries[id] then
			return
		end
		entries[id] =
			{ label = label, dir = dir, session_id = session_id, host = host, names = { label:lower() } }
		table.insert(candidates, {
			id = id,
			title = session_id and ("• " .. label) or label,
			subtitle = (host and (host .. "  ") or "") .. (dir or "") .. (extra or ""),
			icon = host and "server" or label:lower() == home_label and "person" or icon,
			detail = session_id and not host and program_status(local_call, session_id) or nil,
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
			local extra = ""
			if #entry.aliases > 0 then
				extra = "  (" .. table.concat(entry.aliases, ", ") .. ")"
			end
			add(entry.name, entry.dir, extra, nil, local_id(entry.name), "star")
			local added = entries[entry.name]
			for _, alias in ipairs(entry.aliases) do
				table.insert(added.names, alias:lower())
			end
		end
	end
	for _, root in ipairs(smart) do
		local found = rex.exec({ "ls", "-1", root })
		for name in ((found and found.stdout) or ""):gmatch("[^\n]+") do
			add(name, root .. "/" .. name, nil, nil, local_id(name), "folder")
		end
	end

	-- Sessions that are up but aren't bookmarked anywhere still deserve a row.
	for _, session in ipairs((listed and listed.sessions) or {}) do
		add(session.label, nil, "this Mac", nil, session.session_id, "terminal")
	end

	-- Sessions on the other servers declared with rex.host, listed as host/name.
	for _, host in ipairs(rex.servers()) do
		local ok, reply = pcall(function()
			return rex.server(host).call("session.list", {})
		end)
		for _, session in ipairs((ok and reply and reply.sessions) or {}) do
			add(session.label, nil, nil, host, session.session_id)
		end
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

-- The row a picker chose: one session_rows listed, a host/label row from a host
-- the caller can't list, or a name typed into the picker for a new session. Only
-- a known host's label makes a remote row, so a typed name may contain a slash.
local function resolve(entries, row_id)
	local entry = entries[row_id]
	if entry then
		return entry
	end
	local host, label = row_id:match("^(.+)/(.+)$")
	if host then
		for _, known in ipairs((cli()("hosts.list", {}) or {}).hosts or {}) do
			if known.label:lower() == host:lower() then
				return { host = known.label, label = label }
			end
		end
	end
	return { label = row_id, dir = home }
end

-- Opens a picked row on the app client client_id, from any picker. client_id
-- must be the app's own id; an action run with `rex -C … do` gets the CLI's.
-- A missing local session is created and a missing remote one is an error. A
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
	if not target and entry.host then
		error("no session named " .. entry.label .. " on " .. entry.host, 0)
	end
	if not target then
		local created = call("session.create", {
			label = entry.label,
			initial_windows = {
				{
					layout = {
						block = {
							flavor = "com.superlogical.terminal.shell",
							options = { cwd = entry.dir },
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
	mark_seen(call, target)
	bump_recent(call, target)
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
end

-- pick_session's rows in a floating terminal running fzf, the way tmux's
-- display-popup runs tm. shell = "none" keeps zsh and its startup files out of
-- it, since they made the popup slow; the script sets PATH itself.
local function show_popup(ctx, candidates, client_id)
	-- fzf gets a hidden id column, as tm's does, and the rest as the line shown.
	local rows = {}
	for _, item in ipairs(candidates) do
		local text = item.title .. "  " .. item.subtitle
		if item.detail then
			text = text .. "  " .. item.detail
		end
		table.insert(rows, item.id .. "\t" .. text)
	end
	-- The flags and colours are FZF_DEFAULT_OPTS from ~/.zsh/fzf.zsh, which the
	-- tmux popup inherits, plus the arguments tm passes to fzf.
	local script = [[
export PATH="/opt/homebrew/bin:$PATH"
out=$(printf '%s\n' "$3" | fzf --exit-0 --print-query --expect=alt-enter \
	--delimiter='\t' --with-nth=2.. \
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
if [ "$(printf '%s\n' "$out" | sed -n 2p)" = alt-enter ] || [ -z "$sel" ]; then
	sel=$query
fi
if [ -n "$sel" ]; then
	env -u REX_BLOCK -u REX_SESSION -u REX_CLIENT "$1" do popup_select name="$sel" client_id="$2" ||
		{ printf '\nPress Enter to close'; read -r _; }
fi
]]
	rex.call("session.new_layer", {
		session_id = ctx.session_id,
		-- Centred, and smaller than tmux's 60%×40%, since Rex's window is the whole screen.
		bounds = { 0.3, 0.35, 0.4, 0.3 },
		focus = true,
		layout = {
			block = {
				flavor = "com.superlogical.terminal.shell",
				options = {
					shell = "none",
					command = {
						"sh",
						"-c",
						script,
						"show_popup",
						REX_BIN,
						client_id or "",
						table.concat(rows, "\n"),
					},
				},
			},
		},
	})
end

rex.action({
	name = "pick_session",
	title = "Pick a Session…",
	description = "Lists the sessions in ~/.config/tm/config.yaml, the directories under its smart directories, every running session, and the sessions on the other hosts in this file. A name that matches no row starts a new session in your home directory. With a name argument, goes straight to the one session whose name or alias is exactly that or starts with it, and opens the picker when none or several match. client_id names the app client to switch when the CLI runs this, as rtm does.",
	args = { name = "string?", client_id = "string?" },
	run = function(ctx, args)
		-- rex.call is faster, but from a remote session it reaches that server.
		local entries, candidates = session_rows(ctx.server and cli() or rex.call)
		if #candidates == 0 then
			return
		end

		-- Like tm: an exact name or alias wins, otherwise the one name or alias that starts with it.
		local function match_name(typed)
			typed = typed:lower()
			for _, exact in ipairs({ true, false }) do
				local found, count = nil, 0
				for id, entry in pairs(entries) do
					if not entry.host then
						for _, name in ipairs(entry.names) do
							if (exact and name == typed) or (not exact and name:sub(1, #typed) == typed) then
								found, count = id, count + 1
								break
							end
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
		-- A layer runs on the host of the focused session, which has no rex at
		-- REX_BIN and no route back here, so remote sessions get Rex's picker.
		if not chosen and picker() == "tui" and not ctx.server then
			show_popup(ctx, candidates, client_id)
			return
		end
		if not chosen then
			chosen = rex.ui.pick({
				title = "Pick a Session",
				placeholder = "Filter, or type a new session name",
				items = candidates,
				allow_other = true,
			})
			if type(chosen) == "table" then
				chosen = chosen.text:match("^%s*(.-)%s*$")
			end
		end
		if not chosen or chosen == "" then
			return
		end
		go_to(resolve(entries, chosen), client_id)
	end,
})

rex.action({
	name = "default_session",
	title = "Go to My Session",
	description = "Switches to the session named home, creating it in your home directory if it isn't running.",
	run = function(ctx)
		go_to({ label = "home", dir = home }, ctx.client_id)
	end,
})

-- The second half of the popup: the CLI script hands back the row it chose,
-- since the action that opened the layer has already returned.
rex.action({
	name = "popup_select",
	title = "Go to a Session Row (popup)",
	description = "Opens the row with exactly this id, as picking it in Pick a Session… would, and switches the client given by client_id. The popup picker calls it with the row you chose.",
	args = { name = "string", client_id = "string?" },
	run = function(_, args)
		go_to(resolve(session_rows(rex.call), args.name), args.client_id)
	end,
})
