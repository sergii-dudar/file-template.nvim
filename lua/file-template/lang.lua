-- Registry that maps a filetype to its file-template language module.
-- Each module registers itself when its public module is first required.
--
-- A language module is optional. It adds what the core cannot know: language
-- specific match context (Java: package, source set), a guard, default rules and
-- built-in templates. A filetype that only has rules from `setup()` needs none.

require("file-template.types")

local M = {}

---@type table<string, file_template.Language>
local languages = {}

--- Filetype -> module that registers the language for it. The module is required
--- lazily, on the first buffer of that filetype, so nothing language specific is
--- loaded in unrelated projects.
---@type table<string, string>
local language_modules = {
    java = "file-template.lang.java",
}

--- Register a language module for its filetypes.
---@param language file_template.Language
function M.register(language)
    for _, filetype in ipairs(language.filetypes or {}) do
        languages[filetype] = language
    end
end

--- Declare an additional filetype -> language module mapping (for new languages).
---@param filetype string
---@param module string
function M.register_module(filetype, module)
    language_modules[filetype] = module
end

--- Filetypes that may have a language module. Used for the autocmd pattern, so
--- it must be resolvable without loading any module.
---@return string[]
function M.filetypes()
    return vim.tbl_keys(language_modules)
end

--- Whether a filetype has a language module, loaded or not.
---@param filetype string
---@return boolean
function M.has(filetype)
    return language_modules[filetype] ~= nil or languages[filetype] ~= nil
end

--- Return the language module of a filetype, loading it at the first call.
---@param filetype string
---@return file_template.Language|nil
function M.get(filetype)
    if languages[filetype] then
        return languages[filetype]
    end

    local module = language_modules[filetype]
    if not module then
        return nil
    end

    local ok, err = pcall(require, module)
    if not ok then
        vim.notify("file-template: failed to load " .. module .. ": " .. tostring(err), vim.log.levels.ERROR)
        return nil
    end

    return languages[filetype]
end

--- Return every loaded language module by filetype.
---@return table<string, file_template.Language>
function M.all()
    return languages
end

return M
