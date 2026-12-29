---@type vim.lsp.Config
return {
	cmd = { "blood", "lsp" },
	filetypes = { "blood" },
	-- Each entry outranks the next, so workspace members attach at the workspace root.
	root_markers = { "workspace.blood", "package.blood", ".git" },
}
