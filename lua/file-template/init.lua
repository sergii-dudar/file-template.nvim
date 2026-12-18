-- Generic, filetype-agnostic file-template engine.
--
-- Fills a freshly created file with a language template instead of leaving an
-- empty buffer behind. Works with any way of creating a file (neo-tree, fyler,
-- oil, snacks explorer, yazi, plain `:e`), because the trigger is the buffer
-- itself: a blank buffer whose file is missing or zero bytes on disk.
--
-- Templates are LuaSnip snippets resolved by trigger, selected by ordered rules:
-- the rules of the user (`setup({ rules = { <filetype> = { ... } } })`) first,
-- then the default rules of the language module (see `lang/<lang>/rules.lua`).
--
-- Public entry points:
--   setup(opts)        set the options, install the autocmd + `:FileTemplate` command
--   apply(opts)        resolve and expand a template into a buffer
--   pick(opts)         choose a template interactively
--   resolve(bufnr)     inspect what would be applied (used by tests/debugging)

require("file-template.types")

local M = {}

local config = require("file-template.config")
local expand = require("file-template.expand")
local lang = require("file-template.lang")
local matcher = require("file-template.matcher")

local uv = vim.uv or vim.loop

local setup_done = false

--- A buffer is a template candidate only when the user cannot lose anything:
--- normal, writable, empty buffer whose file is missing or empty on disk.
---@param bufnr integer
---@return boolean
local function is_blank_buffer(bufnr)
    if not vim.api.nvim_buf_is_loaded(bufnr) then
        return false
    end
    if vim.bo[bufnr].buftype ~= "" then
        return false
    end
    if not vim.bo[bufnr].modifiable or vim.bo[bufnr].readonly then
        return false
    end
    if vim.bo[bufnr].modified then
        return false
    end

    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    if #lines > 1 then
        return false
    end
    return #lines == 0 or lines[1] == ""
end

--- Whether the file is missing or zero bytes on disk.
---@param path string
---@return boolean
local function is_blank_on_disk(path)
    local stat = uv.fs_stat(path)
    return stat == nil or (stat.type == "file" and stat.size == 0)
end

--- Rules of the user for a filetype, `nil` when the user gave none.
---@param filetype string
---@return file_template.Rule[]|nil
local function user_rules(filetype)
    return config.options.rules[filetype]
end

--- Build the match context for a buffer and resolve its language module.
--- The module is `nil` for a filetype that only has rules of the user.
---@param bufnr integer|nil
---@return file_template.Context|nil ctx, file_template.Language|nil language
function M.context(bufnr)
    bufnr = bufnr or vim.api.nvim_get_current_buf()
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return nil, nil
    end

    local filetype = vim.bo[bufnr].filetype
    local language = lang.get(filetype)
    if not language and not user_rules(filetype) then
        return nil, nil
    end

    local path = vim.api.nvim_buf_get_name(bufnr)
    if path == "" then
        return nil, nil
    end

    ---@type file_template.Context
    local ctx = {
        bufnr = bufnr,
        filetype = filetype,
        path = path,
        dir = vim.fn.fnamemodify(path, ":h"),
        filename = vim.fn.fnamemodify(path, ":t"),
        basename = vim.fn.fnamemodify(path, ":t:r"),
        ext = vim.fn.fnamemodify(path, ":e"),
    }

    if language and language.context then
        ctx = vim.tbl_extend("force", ctx, language.context(ctx) or {})
    end

    return ctx, language
end

--- Where the template of a rule is searched, in order: the `<filetype>-template`
--- snippets of the user (whole-file templates that stay out of normal completion),
--- the built-in templates of the language module, the `<filetype>` snippets.
---@param language file_template.Language|nil
---@param ctx file_template.Context
---@return file_template.SnippetSource[]
local function snippet_sources(language, ctx)
    local sources = { ctx.filetype .. "-template" }
    if language and language.templates then
        sources[#sources + 1] = language.templates
    end
    sources[#sources + 1] = ctx.filetype
    return sources
end

--- Ordered rules for a buffer: the rules of the user, then the default rules of
--- the language module. First match wins, so a catch-all at the end of the user
--- list keeps the default rules unused.
---@param language file_template.Language|nil
---@param ctx file_template.Context
---@return file_template.Rule[]
local function rules_for(language, ctx)
    local rules = vim.list_extend({}, user_rules(ctx.filetype) or {})
    if not language or not language.rules then
        return rules
    end

    local ok, defaults = pcall(language.rules, ctx)
    if not ok then
        vim.notify(
            "file-template: rules failed for " .. language.lang .. ": " .. tostring(defaults),
            vim.log.levels.ERROR
        )
        return rules
    end
    return vim.list_extend(rules, defaults or {})
end

--- Resolve the rule that would be applied to a buffer, without touching it.
---@param bufnr integer|nil
---@return file_template.Rule|nil rule, file_template.Context|nil ctx, file_template.Language|nil language
function M.resolve(bufnr)
    local ctx, language = M.context(bufnr)
    if not ctx then
        return nil, nil, nil
    end
    if language and language.enabled and not language.enabled(ctx) then
        return nil, ctx, language
    end
    return matcher.first_match(rules_for(language, ctx), ctx), ctx, language
end

--- Expand a template into a buffer.
--- Without `opts.trigger` the template is resolved from the rules.
---@param opts? { bufnr?: integer, trigger?: string, choice?: integer, notify?: boolean }
---@return boolean applied
function M.apply(opts)
    opts = opts or {}
    local bufnr = opts.bufnr or vim.api.nvim_get_current_buf()

    local ctx, language = M.context(bufnr)
    if not ctx then
        return false
    end

    local trigger, choice = opts.trigger, opts.choice
    if not trigger then
        if language and language.enabled and not language.enabled(ctx) then
            return false
        end
        local rule = matcher.first_match(rules_for(language, ctx), ctx)
        if not rule then
            return false
        end
        trigger, choice = rule.snippet, rule.choice
    end

    if bufnr ~= vim.api.nvim_get_current_buf() then
        return false
    end

    local ok, err = expand.expand(snippet_sources(language, ctx), trigger, { choice = choice })
    if not ok then
        vim.notify("file-template: " .. tostring(err), vim.log.levels.WARN)
        return false
    end

    vim.b[bufnr].file_template_applied = trigger
    if opts.notify or config.options.notify then
        vim.notify("file-template: applied '" .. trigger .. "' to " .. ctx.filename, vim.log.levels.INFO)
    end
    return true
end

--- Distinct template triggers offered by the rules of the buffer, in rule order.
---@param bufnr integer|nil
---@return { trigger: string, choice: integer|nil, desc: string }[]
function M.candidates(bufnr)
    local ctx, language = M.context(bufnr)
    if not ctx then
        return {}
    end

    local seen, items = {}, {}
    for _, rule in ipairs(rules_for(language, ctx)) do
        local key = rule.snippet .. ":" .. tostring(rule.choice)
        if rule.snippet and not seen[key] then
            seen[key] = true
            items[#items + 1] = {
                trigger = rule.snippet,
                choice = rule.choice,
                desc = rule.desc or rule.snippet,
            }
        end
    end
    return items
end

--- Interactive template selection for the current buffer.
---@param opts? { bufnr?: integer }
function M.pick(opts)
    opts = opts or {}
    local bufnr = opts.bufnr or vim.api.nvim_get_current_buf()

    local items = M.candidates(bufnr)
    if #items == 0 then
        vim.notify(
            "file-template: no templates registered for filetype: " .. tostring(vim.bo[bufnr].filetype),
            vim.log.levels.WARN
        )
        return
    end

    vim.ui.select(items, {
        prompt = "File template",
        format_item = function(item)
            if item.desc == item.trigger then
                return item.trigger
            end
            return ("%-14s %s"):format(item.trigger, item.desc)
        end,
    }, function(item)
        if not item then
            return
        end
        M.apply({ bufnr = bufnr, trigger = item.trigger, choice = item.choice, notify = true })
    end)
end

--- Automatic entry point: a buffer of a supported filetype became available.
---@param bufnr integer
function M.on_filetype(bufnr)
    if not config.options.enabled or vim.g.file_template_enabled == false then
        return
    end
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return
    end
    if vim.b[bufnr].file_template_applied or vim.b[bufnr].file_template_disabled then
        return
    end

    -- Deferred so the buffer content is fully read and the window is settled.
    vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(bufnr) or vim.api.nvim_get_current_buf() ~= bufnr then
            return
        end
        if vim.b[bufnr].file_template_applied then
            return
        end

        local path = vim.api.nvim_buf_get_name(bufnr)
        if path == "" or not is_blank_on_disk(path) or not is_blank_buffer(bufnr) then
            return
        end

        M.apply({ bufnr = bufnr })
    end)
end

--- Filetypes the autocmd listens to: those with a language module and those with
--- rules of the user.
---@return string[]
local function supported_filetypes()
    local seen, filetypes = {}, {}
    for _, filetype in ipairs(vim.list_extend(lang.filetypes(), vim.tbl_keys(config.options.rules))) do
        if not seen[filetype] then
            seen[filetype] = true
            filetypes[#filetypes + 1] = filetype
        end
    end
    return filetypes
end

--- Set the options and install the autocmd + `:FileTemplate` command. Only the first call has an effect.
---@param opts? file_template.Config
function M.setup(opts)
    if setup_done then
        return
    end
    setup_done = true

    config.setup(opts)

    local filetypes = supported_filetypes()
    if #filetypes > 0 then
        vim.api.nvim_create_autocmd("FileType", {
            group = vim.api.nvim_create_augroup("FileTemplate", { clear = true }),
            pattern = filetypes,
            desc = "Fill a newly created empty file with its language template",
            callback = function(event)
                M.on_filetype(event.buf)
            end,
        })
    end

    vim.api.nvim_create_user_command("FileTemplate", function(cmd)
        if cmd.args ~= "" then
            M.apply({ trigger = cmd.args, notify = true })
        else
            M.pick()
        end
    end, {
        nargs = "?",
        desc = "Insert a file template into the current buffer",
        complete = function(arg_lead)
            local seen, triggers = {}, {}
            for _, item in ipairs(M.candidates()) do
                if not seen[item.trigger] and item.trigger:find(arg_lead, 1, true) == 1 then
                    seen[item.trigger] = true
                    triggers[#triggers + 1] = item.trigger
                end
            end
            return triggers
        end,
    })
end

return M
