-- Renames the session the Rex app creates for itself, such as quiet-meadow, to
-- the name of your home directory. Renames only sessions whose shell starts in
-- the home directory and that still carry a server-picked name. init.lua starts
-- this as `rex do <this file> --all`.

local home = os.getenv("HOME")
local label = home and home:match("([^/]+)$") or "home"

local function sessions()
	local ok, res = pcall(rex.call, "session.list", {})
	if not ok or not res then
		return {}
	end
	return res.sessions or {}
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
	-- A session can only be viewed from a connection attached to it.
	pcall(rex.call, "session.attach", { session_id = session_id })
	local ok, view = pcall(rex.call, "session.view", { session_id = session_id })
	if not ok or not view then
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

for _, session in ipairs(sessions()) do
	rename(session)
end

rex.on("session_created", function(_, ev)
	local session = ev.session or {}
	for _ = 1, 10 do
		if rename(session) then
			return
		end
		rex.sleep(0.2)
	end
end)
