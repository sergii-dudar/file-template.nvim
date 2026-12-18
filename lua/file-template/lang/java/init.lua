-- Java language module for the generic file-template engine.
--
-- Adds Java specific match context (package, maven/gradle source set), the
-- default Java rules and the built-in plain Java templates. Registers itself on
-- require.
--
-- A trigger is resolved against the `java-template` LuaSnip filetype first
-- (file-only templates of the user that must not show up in normal completion),
-- then the built-in templates, then the regular `java` snippets, so existing
-- snippets of the user are reused as-is.

require("file-template.types")

local M = {}

local lang = require("file-template.lang")

M.lang = "java"
M.filetypes = { "java" }

--- Maven/Gradle source layout: `<module>/src/<source-set>/java/<package>/<File>.java`.
local SOURCE_ROOT_PATTERN = "/src/([^/]+)/java/"

--- `.java` files that never declare a type named after the file, so any class
--- template would expand to invalid code (`public class package-info {`).
local NON_TYPE_FILES = { ["package-info"] = true, ["module-info"] = true }

---@type table<string, table>|nil
local templates

--- Resolve the dotted package and source set of a Java file from its path.
--- Uses the last `src/<set>/java/` occurrence so nested module paths that
--- themselves contain `src` still resolve correctly.
---@param path string
---@return string|nil package, string|nil source_set
function M.resolve_package(path)
    local package_start, source_set
    local search_from = 1

    while true do
        local match_start, match_end, set = path:find(SOURCE_ROOT_PATTERN, search_from)
        if not match_start then
            break
        end
        package_start, source_set = match_end + 1, set
        search_from = match_start + 1
    end

    if not package_start then
        return nil, nil
    end

    local relative = path:sub(package_start)
    local package_dir = relative:match("^(.*)/[^/]+$")
    if not package_dir or package_dir == "" then
        -- File sits directly in the source root (default package).
        return "", source_set
    end

    return (package_dir:gsub("/", ".")), source_set
end

--- Java fields of the match context: package, source set and the test flag.
---@param ctx file_template.Context
---@return table
function M.context(ctx)
    local package, source_set = M.resolve_package(ctx.path)
    return {
        package = package,
        source_set = source_set,
        is_test = source_set ~= nil and source_set ~= "main",
    }
end

--- Only act on files inside a real Java source root, which keeps templates out
--- of stray `.java` files opened from decompiled sources, scratch dirs, etc.
--- `package-info.java` / `module-info.java` are skipped too: they hold no type,
--- so every rule (the catch-all included) would produce invalid code.
---@param ctx file_template.Context
---@return boolean
function M.enabled(ctx)
    return ctx.package ~= nil and not NON_TYPE_FILES[ctx.basename]
end

--- Default Java rules. The rules of the user are evaluated before them.
---@return file_template.Rule[]
function M.rules()
    return require("file-template.lang.java.rules")
end

--- Built-in Java templates by trigger, built once with the loaded LuaSnip module.
---@param luasnip table
---@return table<string, table>
function M.templates(luasnip)
    templates = templates or require("file-template.lang.java.templates").build(luasnip)
    return templates
end

lang.register(M)

return M
