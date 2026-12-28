-- Picker for past agent sessions. What it knows about each agent comes from
-- session_sources.lua.

local sources = require("config.agents.session_sources")

local M = {}

local PREVIEW_MESSAGES = 8

local function age(time)
	local minutes = math.max(math.floor((os.time() - time) / 60), 0)
	if minutes < 60 then
		return minutes .. "m"
	elseif minutes < 60 * 24 then
		return math.floor(minutes / 60) .. "h"
	end
	return math.floor(minutes / 60 / 24) .. "d"
end

local function find_sessions(source, root)
	local items = source.list(root)
	for _, item in ipairs(items) do
		item.project = vim.fn.fnamemodify(item.cwd, ":~")
		item.text = item.project .. " " .. item.label
	end
	table.sort(items, function(a, b)
		return a.mtime > b.mtime
	end)
	return items
end

local function preview(ctx, source)
	local messages = source.messages(ctx.item, PREVIEW_MESSAGES)
	local lines = {}
	for _, message in ipairs(messages or {}) do
		lines[#lines + 1] = "# " .. (message.role == "user" and "You" or source.label)
		lines[#lines + 1] = ""
		vim.list_extend(lines, vim.split(message.text, "\r?\n"))
		lines[#lines + 1] = ""
	end
	if #lines == 0 then
		lines = { messages and "(no text)" or "(could not read session)" }
	end
	ctx.preview:reset()
	ctx.preview:set_lines(lines)
	ctx.preview:highlight({ ft = "markdown" })
	vim.api.nvim_win_set_cursor(ctx.win, { #lines, 0 })
end

local function report(action, err)
	if err then
		vim.notify(("Could not %s session: %s"):format(action, err), vim.log.levels.ERROR)
	end
end

-- Window options that put a one-line box under the selected row, or above it when
-- there's no room, so the list stays in view.
local function beside_row(picker, width)
	local height_with_border = 3
	local row = picker.list:idx2row(picker.list.cursor)
	if row + height_with_border > vim.api.nvim_win_get_height(picker.list.win.win) then
		row = row - 1 - height_with_border
	end
	return {
		relative = "win",
		win = picker.list.win.win,
		row = row,
		col = 6,
		width = width,
		height = 1,
		zindex = 100,
	}
end

-- Returns a function that puts focus and insert mode back as they are now.
local function save_focus()
	local win, insert = vim.api.nvim_get_current_win(), vim.fn.mode() == "i"
	return function()
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_set_current_win(win)
			vim.cmd(insert and "startinsert!" or "stopinsert")
		end
	end
end

local function ask_name(picker, item, on_name)
	local restore = save_focus()
	local win = beside_row(picker, 60)
	win.keys = { i_esc = { "<esc>", "cancel", mode = "i" } }
	Snacks.input.input({ prompt = "Session name", default = item.name, win = win }, function(name)
		restore()
		name = vim.trim(name or "")
		if name ~= "" and name ~= item.name then
			on_name(name)
		end
	end)
end

local function ask_yes(picker, question, on_yes)
	local restore = save_focus()
	local text = (" %s  y/n "):format(question)
	local function answer(yes)
		return function(self)
			self:close()
			vim.schedule(function()
				restore()
				if yes then
					on_yes()
				end
			end)
		end
	end
	local win = beside_row(picker, vim.api.nvim_strwidth(text))
	vim.cmd.stopinsert()
	Snacks.win(vim.tbl_extend("error", win, {
		text = text,
		border = "rounded",
		backdrop = false,
		enter = true,
		keys = {
			y = answer(true),
			n = answer(false),
			q = answer(false),
			["<esc>"] = answer(false),
			["<cr>"] = answer(false),
		},
	}))
end

---@param tool string?
---@return boolean
function M.supports(tool)
	return sources[tool or ""] ~= nil
end

---Pick a past session, starting with those from Neovim's working directory.
---@param tool string A tool that M.supports
---@param start fun(command: string[], cwd: string) Runs the tool with the chosen session
function M.pick(tool, start)
	local source = sources[tool]
	local root = vim.fn.getcwd()
	local all = false

	local keys = { ["<c-s>"] = { "toggle_all", mode = { "n", "i" } } }
	local hints = ""
	for _, optional in ipairs({ { "fork", "o" }, { "rename", "e" }, { "delete", "x" } }) do
		local action, key = optional[1], optional[2]
		if source[action] then
			keys["<c-" .. key .. ">"] = { action, mode = { "n", "i" } }
			hints = hints .. (", ^%s %s"):format(key, action)
		end
	end

	local function title()
		local scope = all and "all" or vim.fs.basename(root)
		return ("%s: %s (^s %s%s)"):format(source.label, scope, all and "project" or "all", hints)
	end

	local function refresh(picker, cursor)
		picker.list:set_selected()
		picker.list:set_target(cursor, nil, { force = true })
		picker:find({ refresh = true })
	end

	local function open(picker, item, build_command, cwd)
		picker:close()
		if not item then
			return
		end
		if vim.fn.isdirectory(cwd) == 0 then
			if source.own_folder then
				vim.notify(
					("%s can only open this session from %s, which no longer exists"):format(
						source.label,
						item.project
					),
					vim.log.levels.WARN
				)
				return
			end
			cwd = root
		end
		start(build_command(item), cwd)
	end

	Snacks.picker.pick({
		title = title(),
		show_empty = true,
		finder = function()
			return find_sessions(source, not all and root or nil)
		end,
		format = function(item)
			local columns = { { ("%4s  "):format(age(item.mtime)), "SnacksPickerComment" } }
			if all or item.cwd ~= root then
				columns[#columns + 1] = { item.project .. "  ", "SnacksPickerDir" }
			end
			columns[#columns + 1] = { item.label, item.name and "DiagnosticWarn" or nil }
			return columns
		end,
		preview = function(ctx)
			preview(ctx, source)
		end,
		actions = {
			confirm = function(picker, item)
				open(picker, item, source.resume, item and item.cwd)
			end,
			fork = function(picker, item)
				open(picker, item, source.fork, item and source.own_folder and item.cwd or root)
			end,
			rename = function(picker, item)
				if not item then
					return
				end
				ask_name(picker, item, function(name)
					report("rename", source.rename(item, name))
					refresh(picker)
				end)
			end,
			delete = function(picker)
				local items = picker:selected({ fallback = true })
				if #items == 0 then
					return
				end
				local what = #items == 1 and ('"%s"'):format(vim.fn.strcharpart(items[1].label, 0, 30))
					or ("%d sessions"):format(#items)
				local prompt = vim.fn.executable("trash") == 1 and "Move %s to trash?"
					or "Permanently delete %s?"
				ask_yes(picker, prompt:format(what), function()
					local list = picker.list
					local cursor = list.cursor
					for i = 1, list.cursor - 1 do
						if list:is_selected(list:get(i)) then
							cursor = cursor - 1
						end
					end
					cursor = math.max(math.min(cursor, list:count() - #items), 1)
					for _, item in ipairs(items) do
						report("delete", source.delete(item))
					end
					refresh(picker, cursor)
				end)
			end,
			toggle_all = function(picker)
				all = not all
				picker.title = title()
				-- Marks would otherwise outlive the rows they're on, and delete uses them.
				picker.list:set_selected()
				picker:find({ refresh = true })
			end,
		},
		win = { input = { keys = keys }, list = { keys = keys } },
	})
end

return M
