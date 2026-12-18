--- Shared support for the specs: the reef `vim` double plus the parts of the Neovim API that the
--- plugin uses and the double lacks, a blank buffer, and a small LuaSnip double that can render a
--- snippet to lines.
local helper = require("reef.spec_helper")

local M = {}

--- Every module of the plugin. `reset()` unloads them, so each spec gets fresh module state.
M.modules = {
    "file-template",
    "file-template.config",
    "file-template.expand",
    "file-template.lang",
    "file-template.matcher",
    "file-template.lang.java",
    "file-template.lang.java.rules",
    "file-template.lang.java.templates",
}

--- Reset the `vim` double and unload the plugin modules.
--- `state.autocmds` and `state.augroups` record what the plugin installs.
---@return table vim_double
---@return table state
function M.reset()
    local vim_double, state = helper.reset_vim()
    helper.unload(M.modules)

    state.autocmds = {}
    state.augroups = {}
    vim_double.g = {}
    vim_double.b = setmetatable({}, {
        __index = function(tbl, key)
            local value = {}
            rawset(tbl, key, value)
            return value
        end,
    })
    vim_double.tbl_keys = function(tbl)
        local keys = {}
        for key in pairs(tbl) do
            keys[#keys + 1] = key
        end
        return keys
    end
    vim_double.api.nvim_create_augroup = function(name, opts)
        table.insert(state.augroups, { name = name, opts = opts })
        return name
    end
    vim_double.api.nvim_create_autocmd = function(event, opts)
        table.insert(state.autocmds, { event = event, opts = opts })
    end

    return vim_double, state
end

--- Make a buffer that is a template candidate: focused, named, loaded, normal, writable and empty.
--- The file is missing on disk, because `vim.uv.fs_stat` of the double returns nil.
---@param state table
---@param bufnr integer
---@param path string
---@param filetype string
function M.blank_buffer(state, bufnr, path, filetype)
    state.current_buf = bufnr
    state.loaded_buffers[bufnr] = true
    state.buffer_names[bufnr] = path
    state.buffer_lines[bufnr] = { "" }
    vim.bo[bufnr].filetype = filetype
    vim.bo[bufnr].buftype = ""
    vim.bo[bufnr].modifiable = true
    vim.bo[bufnr].readonly = false
    vim.bo[bufnr].modified = false
end

--- Return a sorted copy of a list.
---@param list string[]
---@return string[]
function M.sorted(list)
    local copy = { unpack(list) }
    table.sort(copy)
    return copy
end

--- Build a LuaSnip double. Node constructors return plain tables that `M.render` understands;
--- `calls` records the expansions and the choice changes.
---@param snippets? table<string, table[]> registered snippets by LuaSnip filetype
---@return table luasnip
---@return table calls
function M.luasnip(snippets)
    local calls = { get_snippets = {}, snip_expand = {}, set_choice = {} }
    local luasnip = {
        choice_is_active = false,
        snippet = function(trigger, nodes)
            return { trigger = trigger, nodes = nodes }
        end,
        snippet_node = function(_, nodes)
            return { kind = "snippet_node", nodes = nodes }
        end,
        text_node = function(text)
            return { kind = "text", text = text }
        end,
        insert_node = function(index, default)
            return { kind = "insert", index = index, default = default }
        end,
        function_node = function(fn)
            return { kind = "function", fn = fn }
        end,
        choice_node = function(index, choices)
            return { kind = "choice", index = index, choices = choices }
        end,
    }
    luasnip.get_snippets = function(filetype)
        table.insert(calls.get_snippets, filetype)
        return (snippets or {})[filetype]
    end
    luasnip.snip_expand = function(snippet, opts)
        table.insert(calls.snip_expand, { snippet = snippet, opts = opts })
    end
    luasnip.choice_active = function()
        return luasnip.choice_is_active
    end
    luasnip.set_choice = function(index)
        table.insert(calls.set_choice, index == nil and "nil" or index)
    end
    return luasnip, calls
end

--- Text of one node of the LuaSnip double.
---@param node table
---@param choice integer
---@return string
local function node_text(node, choice)
    if node.kind == "text" then
        return type(node.text) == "table" and table.concat(node.text, "\n") or node.text
    end
    if node.kind == "function" then
        local value = node.fn()
        return type(value) == "table" and table.concat(value, "\n") or value
    end
    if node.kind == "insert" then
        return node.default or ""
    end
    if node.kind == "choice" then
        return node_text(node.choices[choice], choice)
    end
    local parts = {}
    for _, child in ipairs(node.nodes) do
        parts[#parts + 1] = node_text(child, choice)
    end
    return table.concat(parts)
end

--- Render a snippet of the LuaSnip double to buffer lines, as LuaSnip expands it into an empty buffer.
---@param snippet table
---@param choice? integer index used on choice nodes, default 1
---@return string[]
function M.render(snippet, choice)
    local text = node_text({ kind = "snippet_node", nodes = snippet.nodes }, choice or 1)
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line
    end
    return lines
end

return M
