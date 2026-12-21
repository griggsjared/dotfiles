-- TypeScript 7 (tsc --lsp) cannot load tsserver plugins, so Vue projects stay
-- on vtsls (see after/lsp/vtsls.lua). The bundled config is loaded directly to
-- wrap its root_dir; cmd comes from the same chunk because both share its
-- per-root binary cache.
local vue_project = require("config.vue_project")
local base = dofile(vim.api.nvim_get_runtime_file("lsp/tsc.lua", false)[1])

---@type vim.lsp.Config
return {
	cmd = base.cmd,
	root_dir = function(bufnr, on_dir)
		if not vue_project.is_vue(bufnr) then
			base.root_dir(bufnr, on_dir)
		end
	end,
}
