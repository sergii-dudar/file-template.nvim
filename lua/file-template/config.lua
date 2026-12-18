-- Options of file-template.nvim.

require("file-template.types")

local M = {}

---@class file_template.Config
---@field enabled boolean Master switch for automatic expansion.
---@field notify boolean Notify which template was applied automatically.
---@field rules table<string, file_template.Rule[]> Rules by filetype. They are evaluated before the default rules of the language, so a catch-all rule at the end of a list switches the default rules off.
M.defaults = {
    enabled = true,
    notify = false,
    rules = {},
}

---@type file_template.Config
M.options = vim.deepcopy(M.defaults)

--- Set the options. They replace those of an earlier call.
---@param opts? file_template.Config
function M.setup(opts)
    M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
end

return M
