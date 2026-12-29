---@type LazySpec[]
return {
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		lazy = false,
		build = ":TSUpdate",
		init = function()
			vim.api.nvim_create_autocmd("User", {
				pattern = "TSUpdate",
				desc = "Register the Blood parser",
				callback = function()
					require("nvim-treesitter.parsers").blood = {
						install_info = {
							url = "https://github.com/anomalyco/tree-sitter-blood",
							queries = "queries",
						},
					}
				end,
			})
		end,
		opts = {
			install_dir = vim.fn.stdpath("data") .. "/site",
		},
	},
	{
		"nvim-treesitter/nvim-treesitter-context",
		opts = {
			enable = true,
			max_lines = 5,
		},
	},
}
