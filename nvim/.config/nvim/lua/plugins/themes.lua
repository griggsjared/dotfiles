-- NVIM_LOCAL_THEME_DIR names a local theme checkout to use instead of the
-- published plugin (e.g. while developing the theme); unset or not a
-- directory means the published plugin, so the lockfile is the same on
-- every machine and Lazy update pulls theme changes everywhere.
local rpg_dir = vim.env.NVIM_LOCAL_THEME_DIR
local rpg_spec = (
	rpg_dir
	and rpg_dir ~= ""
	and vim.fn.isdirectory(rpg_dir) == 1
	and { dir = rpg_dir }
) or { "griggsjared/rpg.nvim" }

---@type LazySpec
return {
	vim.tbl_extend("force", rpg_spec, {
		priority = 1000,
		lazy = false,
		config = function()
			require("rpg").setup({
				transparent_background = false,
			})
			vim.cmd([[colorscheme rpg]])
		end,
	}),
}
