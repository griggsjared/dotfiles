-- cmd+k keeps Rex's session picker; ctrl+a>o opens the tm-style picker below.
rex.bind("shift+cmd+k", "com.superlogical.terminal.clear")
rex.bind("ctrl+a>o", "pick_session")
rex.bind("ctrl+a>m", "client.palette.toggle")

-- Renames the session Rex creates for itself to the name of your home directory.
-- A reload keeps the watcher that is already listening.
local home = os.getenv("HOME")
local watcher = home .. "/.config/rex/name_session.lua"
local cli = home
	.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
local found = rex.exec({ "pgrep", "-f", 'name_session.lua"? --all' })
if not (found and found.code == 0) then
	rex.exec.start({
		"sh",
		"-c",
		string.format(
			"until env -u REX_BLOCK -u REX_SESSION -u REX_CLIENT %q do --autostart=false %q --all >/dev/null 2>&1; do sleep 2; done",
			cli,
			watcher
		),
	}, { detach = true })
end

-- tmux (~/.tmux.conf)
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
rex.bind("ctrl+a>t", "client.tab.new")
rex.bind("ctrl+a>c", "client.tab.close")
rex.bind("ctrl+a>n", "client.tab.next")
rex.bind("ctrl+a>p", "client.tab.previous")
rex.bind("ctrl+a>1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+a>2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+a>3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+a>4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+a>5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+a>6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+a>7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+a>8", "client.tab.goto", { index = 8 })
rex.bind("ctrl+a>9", "client.tab.goto", { index = 9 })
rex.bind("ctrl+a>v", "pane.split", { direction = "right" })
rex.bind("ctrl+a>s", "pane.split", { direction = "down" })
rex.bind("ctrl+a>x", "pane.close")
rex.bind("ctrl+a>d", "default_session") -- tmux's detach; Rex has none, so go to the home session
rex.bind("ctrl+a>left", "pane.focus", { direction = "left" })
rex.bind("ctrl+a>right", "pane.focus", { direction = "right" })
rex.bind("ctrl+a>up", "pane.focus", { direction = "up" })
rex.bind("ctrl+a>down", "pane.focus", { direction = "down" })
rex.bind("ctrl+a>alt+left", "pane.resize", { amount = 1, direction = "left" })
rex.bind("ctrl+a>alt+right", "pane.resize", { amount = 1, direction = "right" })
rex.bind("ctrl+a>alt+up", "pane.resize", { amount = 1, direction = "up" })
rex.bind("ctrl+a>alt+down", "pane.resize", { amount = 1, direction = "down" })
rex.bind("ctrl+a>r", "client.config.reload")

rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+a>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")
rex.bind("repeat/alt+left", "pane.resize", { amount = 1, direction = "left" })
rex.bind("repeat/alt+right", "pane.resize", { amount = 1, direction = "right" })
rex.bind("repeat/alt+up", "pane.resize", { amount = 1, direction = "up" })
rex.bind("repeat/alt+down", "pane.resize", { amount = 1, direction = "down" })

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

-- Higher rank means the session needs you sooner; idle records are not worth showing.
-- Pickers only accept a fixed set of icon names, so the symbol goes in the text.
local STATE_RANK = { blocked = 4, error = 3, working = 2, done = 1 }
local STATE_SYMBOL = { blocked = "🔔", error = "❌", working = "⏳", done = "✅" }

-- Done and error results count as seen once you switch to the session from here, so
-- they stop showing until the program reports again. Rex does not share the seen state
-- of its own tab indicators, and this resets when the config reloads.
local seen = {}

local function session_records(session_id)
	rex.call("session.attach", { session_id = session_id })
	local view = rex.call("session.view", { session_id = session_id })
	local found = {}
	for _, window in ipairs((view and view.windows) or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				local reply = rex.call("com.superlogical.terminal.program_status", {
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

local function mark_seen(session_id)
	for _, item in ipairs(session_records(session_id)) do
		if item.record.state == "done" or item.record.state == "error" then
			seen[item.key] = item.record.updated_at
		end
	end
end

-- The most urgent unseen status any program in the session reports, such as "✅ pi".
local function program_status(session_id)
	local best, best_rank = nil, 0
	for _, item in ipairs(session_records(session_id)) do
		local rank = STATE_RANK[item.record.state] or 0
		if rank > best_rank and seen[item.key] ~= item.record.updated_at then
			best, best_rank = item.record, rank
		end
	end
	if best then
		return STATE_SYMBOL[best.state] .. (best.effective_app and (" " .. best.effective_app) or "")
	end
end

rex.action({
	name = "pick_session",
	title = "Pick a Session…",
	description = "Lists the sessions in ~/.config/tm/config.yaml, the directories under its smart directories, every running session, and the sessions on the other hosts in this file. A name that matches no row starts a new session in your home directory.",
	run = function()
		local sessions, smart = tm_entries()
		local entries, candidates = {}, {}

		local home_label = (home:match("([^/]+)$") or "home"):lower()

		local function add(label, dir, extra, host, session_id, icon)
			if not label or label == "" then
				return
			end
			local id = host and (host .. "/" .. label) or label
			if entries[id] then
				return
			end
			entries[id] = { dir = dir, session_id = session_id }
			table.insert(candidates, {
				id = id,
				title = session_id and ("• " .. label) or label,
				subtitle = (host and (host .. "  ") or "") .. (dir or "") .. (extra or ""),
				icon = host and "server" or label:lower() == home_label and "person" or icon,
				detail = session_id and not host and program_status(session_id) or nil,
				running = session_id ~= nil,
				index = #candidates + 1,
			})
		end

		local here = {}
		local listed = rex.call("session.list", {})
		for _, session in ipairs((listed and listed.sessions) or {}) do
			here[session.label:lower()] = { id = session.session_id, label = session.label }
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
			add(session.label, nil, nil, nil, session.session_id, "terminal")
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

		if #candidates == 0 then
			return
		end

		table.sort(candidates, function(a, b)
			if a.running ~= b.running then
				return a.running
			end
			return a.index < b.index
		end)
		local chosen = rex.ui.pick({
			title = "Pick a Session",
			placeholder = "Filter, or type a new session name",
			items = candidates,
			allow_other = true,
		})
		if not chosen then
			return
		end
		if type(chosen) == "table" then
			chosen = chosen.text:match("^%s*(.-)%s*$")
			if chosen == "" then
				return
			end
		end
		local entry = entries[chosen] or { dir = home, session_id = local_id(chosen) }
		local target = entry.session_id
		if not target then
			local created = rex.call("session.create", {
				label = chosen,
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
		if target then
			mark_seen(target)
			rex.client.queue("session.select", { session_id = target })
		end
	end,
})

rex.action({
	name = "default_session",
	title = "Go to My Session",
	description = "Switches to the session named after your home directory, creating it there if it isn't running.",
	run = function()
		local label = home:match("([^/]+)$") or "home"
		local listed = rex.call("session.list", {})
		local target
		for _, session in ipairs((listed and listed.sessions) or {}) do
			if session.label:lower() == label:lower() then
				target = session.session_id
			end
		end
		if not target then
			local created = rex.call("session.create", {
				label = label,
				initial_windows = {
					{
						layout = {
							block = {
								flavor = "com.superlogical.terminal.shell",
								options = { cwd = home },
							},
						},
					},
				},
			})
			target = created and created.session_id
		end
		if target then
			mark_seen(target)
			rex.client.queue("session.select", { session_id = target })
		end
	end,
})

-- Appearance and interface settings, which have no config-file settings in this Rex version.
rex.action({
	name = "apply_settings",
	title = "Apply My Settings",
	description = "Applies my font, spacing, theme, cursor trail, pane, animation and notification preferences.",
	run = function()
		-- Shared with Ghostty; needs the ghostty package stowed.
		local theme = home .. "/.config/ghostty/themes/rpg"
		rex.client.queue("client.theme.import", { path = theme })
		rex.client.queue("client.setting.themes.dark.palette", { value = "rpg" })
		rex.client.queue("client.setting.terminal.typography.font", { value = "UbuntuMono Nerd Font" })
		rex.client.queue("client.setting.terminal.typography.size", { value = 18 })
		rex.client.queue("client.setting.terminal.typography.line_height", { value = 16 })
		rex.client.queue("client.setting.terminal.selection.corners", { value = false })
		rex.client.queue("client.setting.terminal.colors.contrast", { value = false })
		rex.client.queue("client.setting.interface.pane_padding.horizontal", { value = 4 })
		rex.client.queue("client.setting.interface.pane_padding.vertical", { value = 4 })
		rex.client.queue("client.setting.terminal.cursor.shaders", { value = true })
		rex.client.queue("client.setting.terminal.cursor.shader", { value = "warp" })
		rex.client.queue(
			"client.setting.interface.toolbar.auto_hide_toolbar",
			{ value = "always_show" }
		)
		rex.client.queue("client.setting.interface.panes.headers", { value = "always_show" })
		rex.client.queue("client.setting.interface.panes.density", { value = "comfortable" })
		rex.client.queue("client.setting.interface.tab_behavior.fill", { value = false })
		rex.client.queue("client.setting.interface.tabs.count", { value = 0 })
		rex.client.queue("client.setting.interface.tabs.shell_icon_theme", { value = "theme" })
		rex.client.queue("client.setting.interface.app_icon.show_app_icon", { value = "dock_only" })
		rex.client.queue("client.setting.interface.animation.style", { value = "snappy" })
		rex.client.queue("client.setting.interface.splits_focus.autobalance", { value = true })
		rex.client.queue("client.setting.interface.pane_padding.program_background", { value = true })
		rex.client.queue("client.setting.interface.active_panes.active_border", { value = false })
		rex.client.queue("client.setting.interface.active_panes.active_border_color", { value = "red" })
		rex.client.queue("client.setting.interface.active_panes.active_border_opacity", { value = 100 })
		rex.client.queue(
			"client.setting.interface.active_panes.active_border_animation",
			{ value = "move" }
		)
		rex.client.queue("client.setting.interface.inactive_panes.content_opacity", { value = 80 })
		rex.client.queue("client.setting.interface.inactive_panes.surface_opacity", { value = 80 })
		rex.client.queue("client.setting.terminal.advanced_fonts.smoothing", { value = false })
		rex.client.queue("client.setting.notifications.activity.status_done", {
			dock_badge = true,
			notifications = true,
			sound = true,
			sound_name = "ready",
			tabs = true,
		})
	end,
})
