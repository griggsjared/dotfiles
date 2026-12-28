-- Where each agent keeps its past sessions. The picker in sessions.lua only
-- uses the fields below, so adding an agent means adding one entry here, keyed by
-- its name in TOOLS in init.lua:
--   label              name shown in titles
--   list(root)         sessions begun in root or below it, or all when root is nil:
--                      { cwd, label, mtime, name? } plus anything the entry needs
--                      except project and text, which the picker sets
--                      name is set only when the user chose one
--   messages(session, limit)  the last messages, oldest first: { role, text }, or
--                      nil when the session can't be read
--   resume(session)    command that opens the session
-- and, where the agent supports them:
--   fork(session)      command that opens a copy
--   rename(session, name), delete(session)  return an error message on failure
--   own_folder         true when sessions only open from the folder they began in
--
-- Agents that write one JSON-lines file per session can use jsonl_source for
-- list, messages, rename and delete.

local function decode(line)
	local ok, entry = pcall(vim.json.decode, line, { luanil = { object = true, array = true } })
	return ok and type(entry) == "table" and entry or nil
end

local function in_project(cwd, root)
	return not root or cwd == root or vim.startswith(cwd, root .. "/")
end

local function message_text(message)
	if type(message.content) == "string" then
		return vim.trim(message.content)
	end
	local parts = {}
	for _, part in ipairs(message.content or {}) do
		if part.type == "text" and part.text then
			parts[#parts + 1] = part.text
		end
	end
	return vim.trim(table.concat(parts, "\n"))
end

-- The latest names the user chose and those the agent made up, by path. A rename
-- can be anywhere in a file, and rg finds them all faster than Lua can read them.
local function jsonl_names(spec)
	local cmd = { "rg", "--no-config", "--no-ignore", "--hidden", "--null", "--no-line-number" }
	vim.list_extend(cmd, { "--with-filename", "--glob=*.jsonl", spec.name_lines, spec.dir() })
	local result = vim.system(cmd, { text = true }):wait()
	local chosen, generated = {}, {}
	for line in (result.stdout or ""):gmatch("[^\n]+") do
		local path, json = line:match("^(%Z+)%z(.*)$")
		local entry = json and decode(json)
		if entry then
			local name, automatic = spec.read_name(entry)
			local names = automatic and generated or chosen
			-- An empty name clears the earlier one.
			names[path] = name ~= "" and (name or names[path]) or nil
		end
	end
	return chosen, generated
end

-- Fills in list, messages, rename and delete for sessions stored as
-- <dir>/<project>/<session>.jsonl, from:
--   dir()              folder holding the project folders
--   name_lines         rg pattern for lines that name a session
--   hidden_names       optional Lua pattern for names to leave out
--   read_name(entry)   the name on such a line, and true if the agent made it up
--   write_name(session, name, last)  type and fields of a line that names the
--                      session; last is the file's final entry
--   read_start(file, root)  the session's folder and first prompt, or nil to leave
--                      it out; stops as early as it can, since files can be large
--   user_text(entry)   what the user typed, or nil for text the agent added
local function jsonl_source(spec)
	function spec.list(root)
		local chosen, generated = jsonl_names(spec)
		local sessions = {}
		for _, path in ipairs(vim.fn.glob(vim.fs.joinpath(spec.dir(), "*", "*.jsonl"), true, true)) do
			local name = chosen[path]
			local hidden = name and spec.hidden_names and name:find(spec.hidden_names)
			local file = not hidden and io.open(path, "r")
			if file then
				local cwd, first = spec.read_start(file, root)
				file:close()
				local stat = cwd and vim.uv.fs_stat(path)
				if stat then
					sessions[#sessions + 1] = {
						path = path,
						cwd = cwd,
						name = name,
						label = name
							or generated[path]
							or (first ~= "" and first:gsub("%s+", " ") or "(no text)"),
						mtime = stat.mtime.sec,
					}
				end
			end
		end
		return sessions
	end

	-- Reads back from the end in growing chunks until there are enough messages.
	function spec.messages(session, limit)
		local file = io.open(session.path, "r")
		if not file then
			return nil
		end
		local size = file:seek("end")
		local chunk = 256 * 1024
		local messages
		repeat
			local start = math.max(size - chunk, 0)
			file:seek("set", start)
			if start > 0 then
				file:read("*l")
			end
			messages = {}
			for line in file:lines() do
				if line:find('"role":"user"', 1, true) or line:find('"role":"assistant"', 1, true) then
					local entry = decode(line)
					local role = entry and entry.message and entry.message.role
					local text = role == "user" and spec.user_text(entry)
						or role == "assistant" and message_text(entry.message)
					if text and text ~= "" then
						messages[#messages + 1] = { role = role, text = text }
					end
				end
			end
			chunk = chunk * 4
		until #messages >= limit or start == 0
		file:close()
		return vim.list_slice(messages, math.max(#messages - limit + 1, 1))
	end

	-- Appends a name the way the agent does, keeping the file's time so the session
	-- stays in place in the list.
	function spec.rename(session, name)
		local stat = vim.uv.fs_stat(session.path)
		local file, err = io.open(session.path, "r+")
		if not (stat and file) then
			return err or "file not found"
		end
		local last
		for line in file:lines() do
			last = line ~= "" and line or last
		end
		local entry = decode(last or "")
		if not entry then
			file:close()
			return "its last line is incomplete"
		end
		file:seek("end", -1)
		local newline = file:read(1) == "\n" and "" or "\n"
		file:seek("end")
		local kind, fields = spec.write_name(session, name, entry)
		-- The type goes first because name_lines looks for it there.
		file:write(newline, ('{"type":"%s",'):format(kind), vim.json.encode(fields):sub(2), "\n")
		file:close()
		vim.uv.fs_utime(session.path, stat.atime.sec, stat.mtime.sec)
	end

	-- A session's subagent runs sit in a folder named after its file.
	function spec.delete(session)
		for _, target in ipairs({ session.path, (session.path:gsub("%.jsonl$", "")) }) do
			if vim.uv.fs_stat(target) then
				if vim.fn.executable("trash") == 1 then
					local result = vim.system({ "trash", target }, { text = true }):wait()
					if result.code ~= 0 then
						return vim.trim(result.stderr or "")
					end
				else
					local ok, err = pcall(vim.fs.rm, target, { recursive = true })
					if not ok then
						return err
					end
				end
			end
		end
	end

	return spec
end

local M = {}

M.pi = jsonl_source({
	label = "Pi",
	resume = function(session)
		return { "pi", "--session", session.path }
	end,
	fork = function(session)
		return { "pi", "--fork", session.path }
	end,

	dir = function()
		return vim.fs.joinpath(
			vim.env.PI_CODING_AGENT_DIR or vim.fs.normalize("~/.pi/agent"),
			"sessions"
		)
	end,
	name_lines = '^\\{"type":"session_info"',
	hidden_names = "^subagent%-",
	read_name = function(entry)
		return entry.name
	end,
	write_name = function(_, name, last)
		return "session_info",
			{
				id = vim.text.hexencode(vim.uv.random(4)):lower(),
				parentId = last.id,
				timestamp = os.date("!%Y-%m-%dT%H:%M:%S.000Z"),
				name = name,
			}
	end,
	read_start = function(file, root)
		local cwd = (decode(file:read("*l") or "") or {}).cwd
		if not cwd or not in_project(cwd, root) then
			return nil
		end
		for line in file:lines() do
			if line:find('"role":"user"', 1, true) then
				local entry = decode(line)
				if entry and entry.message and entry.message.role == "user" then
					return cwd, message_text(entry.message)
				end
			end
		end
	end,
	user_text = function(entry)
		return message_text(entry.message)
	end,
})

-- Claude stores slash commands as tags and marks its own notes as meta.
local function claude_user_text(entry)
	if entry.isMeta or entry.isSidechain or entry.isCompactSummary then
		return nil
	end
	local text = message_text(entry.message)
	local command = vim.startswith(text, "<command-")
		and text:match("<command%-name>(.-)</command%-name>")
	if command then
		return vim.trim(command .. " " .. (text:match("<command%-args>(.-)</command%-args>") or ""))
	end
	return not vim.startswith(text, "<local-command-") and text or nil
end

local function claude_id(session)
	return vim.fn.fnamemodify(session.path, ":t:r")
end

M.claude = jsonl_source({
	label = "Claude",
	own_folder = true,
	resume = function(session)
		return { "claude", "--resume", claude_id(session) }
	end,
	fork = function(session)
		return { "claude", "--resume", claude_id(session), "--fork-session" }
	end,

	dir = function()
		return vim.fs.joinpath(vim.env.CLAUDE_CONFIG_DIR or vim.fs.normalize("~/.claude"), "projects")
	end,
	name_lines = '^\\{"type":"(custom-title|ai-title)"',
	read_name = function(entry)
		return entry.customTitle or entry.aiTitle, entry.customTitle == nil
	end,
	write_name = function(session, name)
		return "custom-title", { customTitle = name, sessionId = claude_id(session) }
	end,
	-- Sessions without a reply are left out: tools that check usage by running
	-- /usage leave hundreds of them.
	read_start = function(file, root)
		local cwd, first
		for line in file:lines() do
			if line:find('"role":"user"', 1, true) or line:find('"role":"assistant"', 1, true) then
				local entry = decode(line)
				local role = entry and entry.message and entry.message.role
				cwd = cwd or (entry and entry.cwd)
				if cwd and not in_project(cwd, root) then
					return nil
				end
				if role == "assistant" and cwd and first then
					return cwd, first
				elseif role == "user" and not first then
					local text = claude_user_text(entry)
					first = text ~= "" and text or nil
				end
			end
		end
	end,
	user_text = claude_user_text,
})

return M
