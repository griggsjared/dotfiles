local M = {}

---Nearest package.json only: a subpackage without the vue/nuxt dependency
---under a Vue root counts as non-Vue.
---@param bufnr integer
---@return boolean
function M.is_vue(bufnr)
	local pkg = vim.fs.find("package.json", {
		upward = true,
		follow = true,
		path = vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)),
	})[1]
	local text = pkg and table.concat(vim.fn.readfile(pkg), "\n") or ""
	return text:find('"vue"%s*:') ~= nil or text:find('"nuxt"%s*:') ~= nil
end

return M
