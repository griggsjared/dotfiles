-- Bundled root_dir reports nil when no oxlint marker is found, which still
-- starts the server rooted at the cwd. Forward only a real root.
local base = dofile(vim.api.nvim_get_runtime_file("lsp/oxlint.lua", false)[1])

---@type vim.lsp.Config
return {
	root_dir = function(bufnr, on_dir)
		base.root_dir(bufnr, function(root)
			if root then
				on_dir(root)
			end
		end)
	end,
}
