---@type LazySpec
return {
	"stevearc/conform.nvim",
	keys = {
		{
			"<leader>gf",
			function()
				require("conform").format({ async = true, lsp_format = true })
			end,
			desc = "Format with conform",
		},
	},
	config = function()
		local util = require("conform.util")
		-- Built-in markers include vite.config.*, which most Vite projects have without oxfmt.
		local oxfmt_root = util.root_file({ ".oxfmtrc.json", ".oxfmtrc.jsonc", "oxfmt.config.ts" })

		-- oxfmt replaces prettier and eslint_d where configured; oxlint LSP code actions fix lint.
		local function without_oxfmt(self, ctx)
			return oxfmt_root(self, ctx) == nil
		end

		require("conform").setup({
			formatters_by_ft = {
				lua = { "stylua" },
				svelte = { "oxfmt", "prettier", "eslint_d" },
				javascript = { "oxfmt", "prettier", "eslint_d" },
				typescript = { "oxfmt", "prettier", "eslint_d" },
				javascriptreact = { "oxfmt", "prettier", "eslint_d" },
				typescriptreact = { "oxfmt", "prettier", "eslint_d" },
				vue = { "oxfmt", "prettier", "eslint_d" },
				css = { "oxfmt", "prettier" },
				json = { "oxfmt" },
				jsonc = { "oxfmt" },
				blade = { "blade-formatter" },
				php = { "pint", "php_cs_fixer", stop_after_first = true },
				python = { "ruff_format" },
				go = { "goimports", "gofmt" },
				c = { "clang-format" },
				cpp = { "clang-format" },
			},
			formatters = {
				pint = {
					inherit = true,
					cwd = util.root_file({ "composer.json", ".git" }),
					require_cwd = true,
					condition = function(_, ctx)
						local root = vim.fs.root(ctx.dirname, { "composer.json", ".git" })
						if not root then
							return false
						end
						return vim.fn.executable(root .. "/vendor/bin/pint") == 1
							or #vim.fs.find(
									{ "pint.json", "pint.json.dist" },
									{ path = ctx.dirname, upward = true, stop = root, follow = true }
								)
								> 0
					end,
				},
				php_cs_fixer = {
					inherit = true,
					cwd = util.root_file({ "composer.json", ".git" }),
					require_cwd = true,
					condition = function(_, ctx)
						local root = vim.fs.root(ctx.dirname, { "composer.json", ".git" })
						if not root then
							return false
						end
						return vim.fn.executable(root .. "/vendor/bin/php-cs-fixer") == 1
							or #vim.fs.find(
									{ ".php-cs-fixer.php", ".php-cs-fixer.dist.php", "php-cs-fixer.php" },
									{ path = ctx.dirname, upward = true, stop = root, follow = true }
								)
								> 0
					end,
				},
				oxfmt = {
					inherit = true,
					cwd = oxfmt_root,
					require_cwd = true,
				},
				eslint_d = {
					inherit = true,
					condition = without_oxfmt,
				},
				prettier = {
					cwd = util.root_file({
						".prettierrc",
						".prettierrc.json",
						".prettierrc.yaml",
						".prettierrc.yml",
						".prettierrc.js",
						".prettierrc.cjs",
						"prettier.config.js",
					}),
					require_cwd = true,
					condition = without_oxfmt,
				},
			},
		})
	end,
}
