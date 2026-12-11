-- Runs for the whole server, started by init.lua as `rex do <this file> --all`.
--
-- Renames the session the Rex app creates for itself, such as quiet-meadow, to
-- "home", if its shell starts in the home directory and it still carries a
-- server-picked name.
--
-- Keeps every program status record in a cache file for the tm picker in
-- rex-tm.lua, so it doesn't ask each pane of each session.

local home = os.getenv("HOME")
local label = "home"

-- Not in .../state/rex, which belongs to the Rex server.
local state_dir = (os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")) .. "/rex-tm"
local cache_path = state_dir .. "/program_status.json"

local function sessions()
	local ok, res = pcall(rex.call, "session.list", {})
	if not ok or not res then
		return {}
	end
	return res.sessions or {}
end

-- A session can only be viewed from a connection attached to it, and attaching
-- returns the view.
local function view_of(session_id)
	local ok, attached = pcall(rex.call, "session.attach", { session_id = session_id })
	return ok and attached and attached.view or nil
end

local function taken()
	for _, session in ipairs(sessions()) do
		if session.label:lower() == label:lower() then
			return true
		end
	end
	return false
end

-- Server-picked names are two lowercase words joined by a hyphen; a name you
-- chose in that form is treated the same.
local function generated(name)
	return name ~= nil and name:match("^%l+%-%l+$") ~= nil
end

-- Returns whether the session's shell runs in the home directory, and whether
-- that could be read at all; a session that just appeared may not have started
-- its shell yet.
local function starts_at_home(session_id)
	local view = view_of(session_id)
	if not view then
		return false, false
	end
	for _, window in ipairs(view.windows or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				local ok2, proc = pcall(rex.call, "com.superlogical.terminal.process", {
					session_id = session_id,
					block_id = block.block_id,
				})
				if not ok2 or not proc then
					return false, false
				end
				if proc.foreground and proc.foreground.cwd then
					return proc.foreground.cwd == home, true
				end
				for _, ancestor in ipairs(proc.ancestors or {}) do
					if ancestor.cwd then
						return ancestor.cwd == home, true
					end
				end
				return false, false
			end
		end
	end
	return false, true
end

-- Returns true when there is nothing left to wait for, so the caller knows
-- whether to look again.
local function rename(session)
	if not session.session_id then
		return true
	end
	if session.label and session.label:lower() == label:lower() then
		return true
	end
	if not generated(session.label) then
		return true
	end
	if taken() then
		return true
	end
	local at_home, known = starts_at_home(session.session_id)
	if not known then
		return false
	end
	if at_home then
		rex.call("session.set_label", { session_id = session.session_id, label = label })
	end
	return true
end

-- session id -> { ["<block id>/<record id>"] = record }, the keys rex-tm.lua
-- uses to remember which records you've seen.
local statuses = {}

local function write_cache()
	local tmp = cache_path .. ".tmp"
	local file = io.open(tmp, "w")
	if not file then
		return
	end
	file:write(rex.json.encode({ heartbeat = os.time(), sessions = statuses }))
	file:close()
	os.rename(tmp, cache_path)
end

-- Statuses arrive in bursts, such as an agent's working and done in quick
-- succession, so one write covers each burst.
local pending
local function save_soon()
	if pending then
		pending:cancel()
	end
	pending = rex.after(0.5, function()
		pending = nil
		write_cache()
	end)
end

local function load_statuses(session_id)
	local found = {}
	local view = view_of(session_id)
	for _, window in ipairs((view and view.windows) or {}) do
		for _, layer in ipairs(window.layers or {}) do
			for _, block in ipairs(layer.blocks or {}) do
				local reply = rex.call("com.superlogical.terminal.program_status", {
					session_id = session_id,
					block_id = block.block_id,
				})
				for _, record in ipairs((reply and reply.records) or {}) do
					found[block.block_id .. "/" .. (record.id or "")] = record
				end
			end
		end
	end
	statuses[session_id] = found
end

rex.exec({ "mkdir", "-p", state_dir })
for _, session in ipairs(sessions()) do
	rename(session)
	load_statuses(session.session_id)
end
write_cache()
-- Lets readers tell a quiet server from a watcher that has stopped.
rex.every(30, write_cache)

rex.on("session_created", function(_, ev)
	local session = ev.session or {}
	for _ = 1, 10 do
		if rename(session) then
			return
		end
		rex.sleep(0.2)
	end
end)

rex.on("terminal.program_status_changed", function(ctx, ev)
	local record = ev.record or {}
	statuses[ctx.session_id] = statuses[ctx.session_id] or {}
	statuses[ctx.session_id][ctx.block_id .. "/" .. (ev.id or "")] = record
	save_soon()
end)

rex.on("terminal.program_status_removed", function(ctx, ev)
	local found = statuses[ctx.session_id] or {}
	for _, id in ipairs(ev.ids or {}) do
		found[ctx.block_id .. "/" .. id] = nil
	end
	save_soon()
end)

rex.on("block_closed", function(ctx, ev)
	local found = statuses[ctx.session_id] or {}
	local prefix = (ev.block_id or "") .. "/"
	for key in pairs(found) do
		if key:sub(1, #prefix) == prefix then
			found[key] = nil
		end
	end
	save_soon()
end)

-- The session is gone, so ctx has no session_id; the event still carries it.
rex.on("session_destroyed", function(_, ev)
	statuses[ev.session_id] = nil
	save_soon()
end)
