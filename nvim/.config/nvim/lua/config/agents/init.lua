-- Coding agents in multiplexer panes next to Neovim. The multiplexer already
-- tracks the panes and what runs in them, so nothing here keeps its own list.
-- Pickers and sends cover agents in Neovim's multiplexer session, never other
-- sessions.
--
-- Each backend provides:
--   list()             agents in Neovim's session, its own tab first:
--                      { id, name, state?, cwd?, title?, tab?, here?, side? }
--                      tab names the agent's tab, such as "2" or "2 build"
--                      here is true for agents in Neovim's tab; side is "left"
--                      or "right" for those in the column on that side of Neovim
--   start(command, cwd, stack)  run command (a tool and its arguments) right of
--                      Neovim, or under the last of stack, one column's agents
--                      top to bottom, evening out their heights
--   send(id, text)     type text into the agent's prompt without submitting
--   focus(agent)       show the agent's tab and move focus to its pane

local past_sessions = require("config.agents.sessions")

local TOOLS = { "pi", "claude", "codex", "cursor-agent" }
-- NVIM_AGENT_CLIS="pi,claude" limits which tools the picker offers to start.
-- Running agents of any tool still show, so they can be focused.
if vim.env.NVIM_AGENT_CLIS and vim.env.NVIM_AGENT_CLIS ~= "" then
	local allowed = vim.split(vim.trim(vim.env.NVIM_AGENT_CLIS), "%s*,%s*")
	TOOLS = vim.tbl_filter(function(tool)
		return vim.tbl_contains(allowed, tool)
	end, TOOLS)
end
-- Program-status apps and process or command names, mapped to the tool shown
-- in the picker. Claude runs as a versioned binary such as 2.1.339 and cursor's
-- agent as node, so their launch names matter too.
local AGENT_NAMES = {
	pi = "pi",
	["pi-bin"] = "pi",
	claude = "claude",
	["claude-code"] = "claude",
	codex = "codex",
	["cursor-agent"] = "cursor-agent",
	agent = "cursor-agent",
}

-- The first name that's a known agent, comparing basenames so paths match too.
local function agent_name(...)
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		local name = type(value) == "string" and AGENT_NAMES[vim.fs.basename(value)]
		if name then
			return name
		end
	end
end

-- Nerd Font glyphs: nf-md-bell_ring, close, progress_clock, check.
local STATE_ICON =
	{ blocked = "\u{f009e}", error = "\u{f0156}", working = "\u{f0996}", done = "\u{f012c}" }
-- Neovim keeps this share of the width; the agent gets the rest.
local EDITOR_RATIO = 0.67
-- Most agents stacked beside Neovim; past this each pane is too short to use.
local MAX_STACK = 3

local function run(cmd, notify)
	local result = vim.system(cmd, { text = true }):wait()
	if result.code ~= 0 then
		if notify ~= false then
			vim.notify(
				table.concat(cmd, " ", 1, 2) .. ": " .. vim.trim(result.stderr or ""),
				vim.log.levels.ERROR
			)
		end
		return nil
	end
	return result.stdout
end

local function run_json(cmd)
	local out = run(cmd, false)
	if not out or out == "" then
		return nil
	end
	local ok, decoded = pcall(vim.json.decode, out)
	return ok and decoded or nil
end

-- This tab's agents first, keeping each group in the multiplexer's layout order.
local function here_first(agents)
	local sorted = vim.tbl_filter(function(agent)
		return agent.here
	end, agents)
	return vim.list_extend(
		sorted,
		vim.tbl_filter(function(agent)
			return not agent.here
		end, agents)
	)
end

local rex = {}

function rex.list()
	local me = run_json({ "rex", "block", "inspect", vim.env.REX_BLOCK, "--json" })
	local window = me and me.block and me.block.window_id
	if not window then
		return {}
	end
	local listed = run_json({ "rex", "block", "ls", "-s", me.session_id, "--json" }) or {}
	local rects = {}
	local view = run_json({ "rex", "session", "inspect", me.session_id, "--json" }) or {}
	local function collect(node)
		if type(node) ~= "table" then
			return
		end
		if node.block_id and node.rect then
			rects[node.block_id] = node.rect
		end
		for _, child in pairs(node) do
			collect(child)
		end
	end
	collect(view.windows)
	-- Rex's default labels, such as "Window 13aa1e79", only repeat the ID.
	local tabs, positions = {}, {}
	for i, w in ipairs(view.windows or {}) do
		local label = w.label or ""
		tabs[w.window_id] = label:match("^Window %x+$") and tostring(i) or ("%d %s"):format(i, label)
		positions[w.window_id] = i
	end
	-- rect is { x, y, width, height } as fractions of the tab.
	local mine = rects[vim.env.REX_BLOCK]
	local function beside(rect)
		local near = function(a, b)
			return math.abs(a - b) < 0.01
		end
		if
			mine == nil
			or rect == nil
			or rect[2] < mine[2] - 0.01
			or rect[2] + rect[4] > mine[2] + mine[4] + 0.01
		then
			return nil
		end
		if near(rect[1], mine[1] + mine[3]) then
			return "right"
		end
		if near(rect[1] + rect[3], mine[1]) then
			return "left"
		end
	end
	local found = {}
	for _, block in ipairs(listed.blocks or {}) do
		if block.block_id ~= vim.env.REX_BLOCK then
			local status = run_json({ "rex", "block", "call", "-b", block.block_id, "program_status" })
				or {}
			local record = (status.records or {})[1] or {}
			local process = run_json({ "rex", "block", "call", "-b", block.block_id, "process" }) or {}
			local foreground = process.foreground or {}
			-- cursor's agent runs node from its install folder; nothing else names it.
			local installed_as = (foreground.path or ""):match("/share/(cursor%-agent)/")
			local name = agent_name(record.effective_app, foreground.name, foreground.argv0, installed_as)
			if name then
				local title = (run_json({ "rex", "block", "call", "-b", block.block_id, "title" }) or {}).title
				found[#found + 1] = {
					id = block.block_id,
					name = name,
					state = record.state,
					cwd = foreground.cwd,
					title = title,
					tab = tabs[block.window_id],
					tab_index = positions[block.window_id],
					owner = block.owner,
					here = block.window_id == window,
					side = block.window_id == window and beside(rects[block.block_id]) or nil,
				}
			end
		end
	end
	return here_first(found)
end

function rex.start(command, cwd, stack)
	local tool = command[1]
	local below = stack[#stack]
	local created = run_json(vim.list_extend({
		"rex",
		"split",
		"-b",
		below or vim.env.REX_BLOCK,
		below and "--split=below" or "--split=right",
		"--interactive",
		"--label",
		tool,
		"-c",
		cwd,
		"--json",
		"--",
	}, command))
	local block = created and created.block_ids and created.block_ids[1]
	local me = run_json({ "rex", "block", "inspect", vim.env.REX_BLOCK, "--json" })
	if not (block and me) then
		vim.notify("rex split: could not start " .. tool, vim.log.levels.ERROR)
		return
	end
	if below then
		-- Each border gets the share that leaves the panes under it equal: with
		-- three panes, the top border is at 1/3 and the next at 1/2 of what's left.
		local column = vim.list_extend(vim.deepcopy(stack), { block })
		for i = 1, #column - 1 do
			run({
				"rex",
				"api",
				"call",
				"session.resize_pane",
				vim.json.encode({
					session_id = me.session_id,
					direction = "vertical",
					before_block_id = column[i],
					after_block_id = column[i + 1],
					ratio = 1 / (#column - i + 1),
				}),
			}, false)
		end
		return
	end
	-- Autobalance overrides split --ratio, so the size is set once the pane exists.
	run({
		"rex",
		"api",
		"call",
		"session.resize_pane",
		vim.json.encode({
			session_id = me.session_id,
			direction = "horizontal",
			before_block_id = vim.env.REX_BLOCK,
			after_block_id = block,
			ratio = EDITOR_RATIO,
		}),
	})
end

-- Pasted, not typed: typing "@" opens pi's file picker. Older Rex servers,
-- such as on remote hosts, lack input, so the paste is spelled out for write.
function rex.send(id, text)
	return run({
		"rex",
		"block",
		"call",
		"-b",
		id,
		"input",
		vim.json.encode({ parts = { { paste = text } } }),
	}, false) ~= nil or run({
		"rex",
		"block",
		"call",
		"-b",
		id,
		"write",
		vim.json.encode({ data = "\27[200~" .. text .. "\27[201~" }),
	}) ~= nil
end

-- rex focus moves the session's focus, but the app keeps showing its own tab,
-- so the app that shows the pane is asked to switch tabs too.
function rex.focus(agent)
	if not agent.here and agent.owner and agent.tab_index then
		run({
			"rex",
			"-C",
			agent.owner,
			"do",
			"client.tab.goto",
			"index=" .. agent.tab_index,
		})
	end
	run({ "rex", "focus", agent.id })
end

local tmux = {}

-- tmux has no program status, so agents started here are tagged with @agent;
-- the process name catches agents started by hand.
function tmux.list()
	local out = run({
		"tmux",
		"list-panes",
		"-s",
		"-t",
		vim.env.TMUX_PANE,
		"-F",
		"#{pane_id}\t#{window_id}\t#{window_index} #{window_name}\t#{pane_left}\t#{pane_top}\t#{pane_right}\t#{pane_bottom}\t#{@agent}\t#{pane_current_command}\t#{pane_current_path}\t#{pane_title}",
	}, false) or ""
	local panes, mine = {}, nil
	for line in out:gmatch("[^\n]+") do
		local f = vim.split(line, "\t", { plain = true })
		local pane = {
			id = f[1],
			window = f[2],
			tab = f[3],
			left = tonumber(f[4]),
			top = tonumber(f[5]),
			right = tonumber(f[6]),
			bottom = tonumber(f[7]),
			tag = f[8],
			command = f[9],
			cwd = f[10],
			title = table.concat(f, "\t", 11),
		}
		panes[#panes + 1] = pane
		if pane.id == vim.env.TMUX_PANE then
			mine = pane
		end
	end
	local found = {}
	for _, pane in ipairs(panes) do
		local name = pane ~= mine and agent_name(pane.tag, pane.command)
		if name then
			local here = mine ~= nil and pane.window == mine.window
			found[#found + 1] = {
				id = pane.id,
				name = name,
				cwd = pane.cwd,
				title = pane.title,
				tab = pane.tab,
				here = here,
				-- tmux puts a one-cell border between panes.
				side = here
						and pane.top >= mine.top
						and pane.bottom <= mine.bottom
						and (pane.left == mine.right + 2 and "right" or pane.right + 2 == mine.left and "left")
					or nil,
			}
		end
	end
	return here_first(found)
end

function tmux.start(command, cwd, stack)
	local below = stack[#stack]
	local pane = run({
		"tmux",
		"split-window",
		below and "-v" or "-h",
		"-d",
		"-t",
		below or vim.env.TMUX_PANE,
		"-l",
		below and "50%" or ("%d%%"):format(math.floor((1 - EDITOR_RATIO) * 100 + 0.5)),
		"-c",
		cwd,
		"-P",
		"-F",
		"#{pane_id}",
		table.concat(vim.tbl_map(vim.fn.shellescape, command), " "),
	})
	if pane then
		run({ "tmux", "set-option", "-p", "-t", vim.trim(pane), "@agent", command[1] })
		if below then
			run({ "tmux", "select-layout", "-E", "-t", vim.trim(pane) })
		end
	end
end

-- Pasted, not typed: typing "@" opens pi's file picker.
function tmux.send(id, text)
	local buffer = "agents-" .. id
	local loaded = vim.system({ "tmux", "load-buffer", "-b", buffer, "-" }, { stdin = text }):wait()
	return loaded.code == 0
		and run({ "tmux", "paste-buffer", "-p", "-d", "-b", buffer, "-t", id }) ~= nil
end

function tmux.focus(agent)
	run({ "tmux", "select-window", "-t", agent.id })
	run({ "tmux", "select-pane", "-t", agent.id })
end

-- Rex wins when Neovim runs in tmux inside Rex.
local function backend()
	if vim.env.REX_BLOCK and vim.env.REX_BLOCK ~= "" then
		return rex
	end
	if vim.env.TMUX and vim.env.TMUX_PANE then
		return tmux
	end
	vim.notify("Not running inside Rex or tmux", vim.log.levels.WARN)
end

-- The terminal title is the one place every agent can put a session name, but
-- titles also hold the app name, folder, host or spinner. Keep only the parts
-- that aren't one of those, and show nothing extra when that leaves nothing.
local function session_label(agent)
	local folder = agent.cwd and vim.fs.basename(agent.cwd)
	local kept = {}
	for part in vim.gsplit(agent.title or "", " [-|·—] ") do
		part = vim.trim(part:gsub("^[^%w%p]+", ""))
		local lower = part:lower()
		if
			part ~= ""
			and part ~= folder
			and part ~= agent.cwd
			and part ~= vim.fn.hostname()
			and lower ~= agent.name
			and not lower:find("^" .. vim.pesc(agent.name) .. "[%s%-]")
			and not AGENT_NAMES[lower:gsub(" ", "-")]
			and lower ~= "pi-bolt"
			and not lower:match("^[~/]")
		then
			kept[#kept + 1] = part
		end
	end
	return table.concat(kept, " - ")
end

local function format_agent(agent)
	local label = session_label(agent)
	local labelled = label ~= "" and ("%s: %s"):format(agent.name, label) or agent.name
	local tab = not agent.here and agent.tab and ("  [tab %s]"):format(agent.tab) or ""
	local icon = STATE_ICON[agent.state]
	return "• " .. labelled .. tab .. (icon and "  " .. icon or "")
end

local function send(text)
	local mux = backend()
	if not mux then
		return
	end
	local function deliver(agent)
		if agent and mux.send(agent.id, text) then
			mux.focus(agent)
		end
	end
	local agents = mux.list()
	if #agents == 0 then
		vim.notify("No agent in this session", vim.log.levels.WARN)
	elseif #agents == 1 then
		deliver(agents[1])
	else
		vim.ui.select(agents, { prompt = "Send to agent:", format_item = format_agent }, deliver)
	end
end

-- Running agents come first, this tab's before other tabs', and are focused
-- when picked; the installed tools follow and start a new agent.
local function open_agent()
	local mux = backend()
	if not mux then
		return
	end
	local items = mux.list()
	-- A new agent stacks under the agents beside Neovim, which both multiplexers
	-- list in layout order: the right column when it has any, else the left.
	-- Agents anywhere else never get split.
	local columns = { left = {}, right = {} }
	for _, agent in ipairs(items) do
		if agent.side then
			table.insert(columns[agent.side], agent.id)
		end
	end
	local stack = #columns.right > 0 and columns.right or columns.left
	if #stack >= MAX_STACK then
		vim.notify(("%d agents beside Neovim already; close one to add another"):format(MAX_STACK))
		if #items == 0 then
			return
		end
	else
		for _, tool in ipairs(TOOLS) do
			if vim.fn.executable(tool) == 1 then
				items[#items + 1] = { tool = tool }
			end
		end
	end
	local function open(item)
		if not item then
			return
		end
		if item.tool then
			mux.start({ item.tool }, vim.fn.getcwd(), stack)
		else
			mux.focus(item)
		end
	end
	local keys = { ["<c-s>"] = { "past_sessions", mode = { "n", "i" } } }
	vim.ui.select(items, {
		prompt = "Agent:",
		snacks = {
			on_change = function(picker, item)
				picker.title = item and past_sessions.supports(item.tool) and "Agent (^s: past sessions)"
					or "Agent"
				picker:update_titles()
			end,
			actions = {
				past_sessions = function(picker, item)
					if not (item and past_sessions.supports(item.tool)) then
						return
					end
					picker:close()
					-- Closing leaves insert mode, which would reach the new picker's input.
					vim.schedule(function()
						past_sessions.pick(item.tool, function(command, cwd)
							mux.start(command, cwd, stack)
						end)
					end)
				end,
			},
			win = { input = { keys = keys }, list = { keys = keys } },
		},
		format_item = function(item)
			return item.tool or format_agent(item)
		end,
	}, open)
end

local function file_path()
	local path = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
	return path ~= "" and path or nil
end

local function reference()
	local path = file_path()
	if not path then
		return nil
	end
	local mode = vim.fn.mode()
	if mode == "v" or mode == "V" or mode == "\022" then
		local first, last = vim.fn.getpos("v"), vim.fn.getpos(".")
		if first[2] > last[2] or (first[2] == last[2] and first[3] > last[3]) then
			first, last = last, first
		end
		if mode == "V" or mode == "\022" then
			if first[2] == last[2] then
				return ("@%s :L%d"):format(path, first[2])
			end
			return ("@%s :L%d-L%d"):format(path, first[2], last[2])
		end
		if first[2] == last[2] then
			return ("@%s :L%d:C%d-C%d"):format(path, first[2], first[3], last[3])
		end
		return ("@%s :L%d:C%d-L%d:C%d"):format(path, first[2], first[3], last[2], last[3])
	end
	local cursor = vim.api.nvim_win_get_cursor(0)
	return ("@%s :L%d:C%d"):format(path, cursor[1], cursor[2] + 1)
end

-- Lists such as Trouble or quickfix have no file to point at, so their selected
-- text, or the line under the cursor, goes as it is.
local function buffer_text()
	local mode = vim.fn.mode()
	local lines
	if mode == "v" or mode == "V" or mode == "\022" then
		lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
	else
		lines = { vim.api.nvim_get_current_line() }
	end
	local text = vim.trim(table.concat(lines, "\n"))
	return text ~= "" and text or nil
end

vim.keymap.set("n", "<leader>cc", open_agent, { desc = "Open agent" })
vim.keymap.set({ "n", "x" }, "<leader>ct", function()
	local ref = vim.bo.buftype == "" and reference()
	local text = ref and (ref .. " ") or buffer_text()
	if text then
		vim.cmd("normal! \27")
		send(text)
	end
end, { desc = "Send reference or text to agent" })
vim.keymap.set("n", "<leader>cf", function()
	local path = file_path()
	if path then
		send("@" .. path .. " ")
	end
end, { desc = "Send file to agent" })
