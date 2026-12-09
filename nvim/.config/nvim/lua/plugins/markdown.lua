---@type LazySpec
return {
	"MeanderingProgrammer/render-markdown.nvim",
	dependencies = { "nvim-treesitter/nvim-treesitter", "echasnovski/mini.icons" },
	ft = { "markdown", "codecompanion" },
	opts = {
		heading = {
			position = "inline",
		},
	},
}
