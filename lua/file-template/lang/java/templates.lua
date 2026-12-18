-- Built-in whole-file Java templates of the file-template engine.
--
-- Plain Java only, no framework. They are kept in a table of the plugin and are
-- NOT registered in LuaSnip, so they never show up in normal completion while
-- typing; they are looked up by trigger only when a template is applied.
-- A snippet of the user with the same trigger under the LuaSnip filetype
-- `java-template` wins over a built-in template.

local M = {}

--- Package declaration of the current buffer with the empty line after it.
--- Nothing for a file in the default package or outside a Java source root.
---@return string[]|string
local function package_lines()
    local package = require("file-template.lang.java").resolve_package(vim.api.nvim_buf_get_name(0))
    if not package or package == "" then
        return ""
    end
    return { "package " .. package .. ";", "", "" }
end

--- Class name of the current buffer: the file name without its extension.
---@return string
local function class_name()
    return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t:r")
end

--- Build the built-in templates with the given LuaSnip module.
---@param luasnip table
---@return table<string, table> templates snippet by trigger
function M.build(luasnip)
    local s = luasnip.snippet
    local sn = luasnip.snippet_node
    local t = luasnip.text_node
    local i = luasnip.insert_node
    local f = luasnip.function_node
    local c = luasnip.choice_node

    return {
        class = s("class", {
            f(package_lines),
            t("public class "),
            f(class_name),
            t({ " {", "", "\t" }),
            i(0),
            t({ "", "}" }),
        }),
        abstract = s("abstract", {
            f(package_lines),
            t("public abstract class "),
            f(class_name),
            t({ " {", "", "\t" }),
            i(0),
            t({ "", "}" }),
        }),
        interface = s("interface", {
            f(package_lines),
            t("public interface "),
            f(class_name),
            t({ " {", "", "\t" }),
            i(0),
            t({ "", "}" }),
        }),
        enum = s("enum", {
            f(package_lines),
            t("public enum "),
            f(class_name),
            t({ " {", "", "\t" }),
            i(1, "VALUE"),
            t({ ";", "", "\t" }),
            i(0),
            t({ "", "}" }),
        }),
        record = s("record", {
            f(package_lines),
            t("public record "),
            f(class_name),
            t("("),
            i(1),
            t({ ") {", "", "\t" }),
            i(0),
            t({ "", "}" }),
        }),
        exception = s("exception", {
            f(package_lines),
            t("public class "),
            f(class_name),
            t(" extends "),
            c(1, {
                t("RuntimeException"),
                t("Exception"),
                sn(nil, { i(1, "ParentException") }),
            }),
            t({ " {", "", "\t" }),
            t("public "),
            f(class_name),
            t({ "(String message) {", "\t\tsuper(message);", "\t}", "", "\t" }),
            t("public "),
            f(class_name),
            t({ "(String message, Throwable cause) {", "\t\tsuper(message, cause);", "\t}", "", "\t" }),
            i(0),
            t({ "", "}" }),
        }),
        test = s("test", {
            f(package_lines),
            t({ "import org.junit.jupiter.api.Test;", "", "class " }),
            f(class_name),
            t({ " {", "", "\t@Test", "\tvoid " }),
            i(1, "shouldDoSomething"),
            t({ "() {", "\t\t" }),
            i(0),
            t({ "", "\t}", "}" }),
        }),
    }
end

return M
