---@type LazySpec
return {
	"echasnovski/mini.icons",
	lazy = true,
	opts = {},
	-- lualine and render-markdown ask for nvim-web-devicons; this answers for it.
	init = function()
		package.preload["nvim-web-devicons"] = function()
			require("mini.icons").mock_nvim_web_devicons()
			return package.loaded["nvim-web-devicons"]
		end
	end,
}
