-- Relays the Program Status Protocol (OSC 7501) between programs in terminal
-- buffers and the terminal Neovim runs in, so a tab can show that an agent
-- such as pi is working, waiting on you, or done.
--
-- Programs report only after the terminal answers their support query, and
-- Neovim's built-in terminal never answers it. This module asks the outer
-- terminal once and gives programs that answer, so nothing turns on in
-- terminals without support.

local PREFIX = "\27]7501;"
-- Neovim passes sequences to TermRequest and TermResponse without their terminator.
local QUERY = PREFIX .. "?"
local ST = "\27\\"

local group = vim.api.nvim_create_augroup("config.program_status", { clear = true })

local outer_support_reply ---@type string?
local reporting = {} ---@type table<integer, true>

vim.api.nvim_create_autocmd("UIEnter", {
	group = group,
	desc = "Ask the outer terminal whether it supports program status",
	callback = function()
		vim.api.nvim_ui_send(QUERY .. ST)
	end,
})

vim.api.nvim_create_autocmd("TermResponse", {
	group = group,
	desc = "Remember the outer terminal's reply, which starts with the query",
	callback = function(args)
		local sequence = args.data.sequence
		if vim.startswith(sequence, QUERY) then
			outer_support_reply = sequence
		end
	end,
})

vim.api.nvim_create_autocmd("TermRequest", {
	group = group,
	desc = "Relay program status between terminal buffers and the outer terminal",
	callback = function(args)
		local sequence = args.data.sequence
		if sequence == QUERY then
			if outer_support_reply then
				vim.api.nvim_chan_send(vim.bo[args.buf].channel, outer_support_reply .. ST)
			end
		elseif vim.startswith(sequence, PREFIX) then
			reporting[args.buf] = true
			vim.api.nvim_ui_send(sequence .. args.data.terminator)
		end
	end,
})

vim.api.nvim_create_autocmd("TermClose", {
	group = group,
	desc = "Clear program status left by a closed terminal",
	callback = function(args)
		if not reporting[args.buf] then
			return
		end
		reporting[args.buf] = nil
		-- Every terminal's reports land in one shared record, so clear only after
		-- the last reporting terminal closes.
		if next(reporting) == nil then
			vim.api.nvim_ui_send(PREFIX .. "state=clear" .. ST)
		end
	end,
})
