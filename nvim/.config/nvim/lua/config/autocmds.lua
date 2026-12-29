local group = vim.api.nvim_create_augroup("config.autocmds", { clear = true })

-- Reload files changed outside Neovim
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold" }, {
	group = group,
	pattern = "*",
	command = "checktime",
	desc = "Check for external file changes",
})

vim.api.nvim_create_autocmd("TextYankPost", {
	group = group,
	callback = function()
		-- hl_op is 0.13+; on_yank is its deprecated predecessor
		(vim.hl.hl_op or vim.hl.on_yank)()
	end,
	desc = "Highlight yanked text",
})

vim.filetype.add({ extension = { blood = "blood" } })

-- Treat .env and .env.* files as shell-style env files
vim.filetype.add({
	filename = { [".env"] = "sh" },
	pattern = { ["%.env%..+"] = "sh" },
})
