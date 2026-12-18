local helper = require("reef.spec_helper")
local support = require("file-template.support")

describe("file-template", function()
    local file_template
    local config
    local lang
    local state
    local expand
    local toy

    --- A made-up language: the core specs must not depend on the Java module.
    local function toy_language()
        return {
            lang = "toy",
            filetypes = { "toy" },
            context = function(ctx)
                return { package = "pkg." .. ctx.basename, source_set = "main" }
            end,
            enabled = function(ctx)
                return ctx.basename ~= "skip"
            end,
            rules = function()
                return {
                    { snippet = "default-a", filename = { "A*" }, desc = "Default A" },
                    { snippet = "fallback" },
                }
            end,
            templates = function()
                return {}
            end,
        }
    end

    --- Messages of the notifications so far.
    local function messages()
        local list = {}
        for _, notification in ipairs(state.notifications) do
            list[#list + 1] = notification.message
        end
        return list
    end

    before_each(function()
        _, state = support.reset()

        expand = { calls = {}, ok = true, err = nil }
        expand.expand = function(sources, trigger, opts)
            table.insert(expand.calls, { sources = sources, trigger = trigger, opts = opts })
            return expand.ok, expand.err
        end
        helper.stub_module("file-template.expand", expand)

        lang = require("file-template.lang")
        toy = toy_language()
        lang.register(toy)
        config = require("file-template.config")
        file_template = require("file-template")
    end)

    after_each(function()
        helper.clear_stub_modules({ "file-template.expand" })
        package.preload["file-template.toy"] = nil
        package.loaded["file-template.toy"] = nil
    end)

    describe("context", function()
        it("has the path parts of the buffer and the fields of the language module", function()
            -- given
            support.blank_buffer(state, 3, "/p/app/dir/Alpha.toy", "toy")

            -- when
            local ctx, language = file_template.context(3)

            -- then
            assert.are.same({
                bufnr = 3,
                filetype = "toy",
                path = "/p/app/dir/Alpha.toy",
                dir = "/p/app/dir",
                filename = "Alpha.toy",
                basename = "Alpha",
                ext = "toy",
                package = "pkg.Alpha",
                source_set = "main",
            }, ctx)
            assert.are.equal(toy, language)
        end)

        it("uses the current buffer by default", function()
            support.blank_buffer(state, 4, "/p/Beta.toy", "toy")

            assert.are.equal(4, file_template.context().bufnr)
        end)

        it("accepts a language module without a context function", function()
            -- given
            toy.context = nil
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            local ctx = file_template.context(3)

            -- then
            assert.are.equal("Alpha", ctx.basename)
            assert.is_nil(ctx.package)
        end)

        it("has no language module for a filetype that only has rules of the user", function()
            -- given
            file_template.setup({ rules = { sh = { { snippet = "script" } } } })
            support.blank_buffer(state, 3, "/p/bin/run.sh", "sh")

            -- when
            local ctx, language = file_template.context(3)

            -- then
            assert.are.equal("run", ctx.basename)
            assert.are.equal("sh", ctx.ext)
            assert.is_nil(ctx.package)
            assert.is_nil(language)
        end)

        it("is nil for a filetype without a module and without rules", function()
            support.blank_buffer(state, 3, "/p/notes.md", "markdown")

            assert.is_nil(file_template.context(3))
        end)

        it("is nil for a buffer without a name and for a buffer that is not valid", function()
            support.blank_buffer(state, 3, "", "toy")

            assert.is_nil(file_template.context(3))
            assert.is_nil(file_template.context(false))
        end)
    end)

    describe("resolve", function()
        it("uses the default rules of the language when the user has no rules", function()
            -- given
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            local rule, ctx, language = file_template.resolve(3)

            -- then
            assert.are.equal("default-a", rule.snippet)
            assert.are.equal("Alpha", ctx.basename)
            assert.are.equal(toy, language)
        end)

        it("asks the rules of the user before the default rules", function()
            -- given
            file_template.setup({
                rules = {
                    toy = {
                        { snippet = "mine", packages = { "pkg.Al*" } },
                        { snippet = "mine-b", filename = { "B*" } },
                    },
                },
            })

            -- then
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
            assert.are.equal("mine", file_template.resolve(3).snippet)
            support.blank_buffer(state, 4, "/p/Beta.toy", "toy")
            assert.are.equal("mine-b", file_template.resolve(4).snippet)
        end)

        it("falls to the default rules when no rule of the user matches", function()
            -- given
            file_template.setup({ rules = { toy = { { snippet = "mine-b", filename = { "B*" } } } } })

            -- then
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
            assert.are.equal("default-a", file_template.resolve(3).snippet)
            support.blank_buffer(state, 4, "/p/Other.toy", "toy")
            assert.are.equal("fallback", file_template.resolve(4).snippet)
        end)

        it("never reaches the default rules after a catch-all rule of the user", function()
            -- given
            file_template.setup({
                rules = { toy = { { snippet = "mine-b", filename = { "B*" } }, { snippet = "mine-all" } } },
            })
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- then
            assert.are.equal("mine-all", file_template.resolve(3).snippet)
        end)

        it("gives the default rule function the context", function()
            -- given
            local seen
            toy.rules = function(ctx)
                seen = ctx
                return {}
            end
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            local rule, ctx = file_template.resolve(3)

            -- then
            assert.is_nil(rule)
            assert.are.equal(ctx, seen)
        end)

        it("returns no rule but the context when the guard of the language says no", function()
            -- given
            support.blank_buffer(state, 3, "/p/skip.toy", "toy")

            -- when
            local rule, ctx, language = file_template.resolve(3)

            -- then
            assert.is_nil(rule)
            assert.are.equal("skip", ctx.basename)
            assert.are.equal(toy, language)
        end)

        it("works for a filetype that only has rules of the user", function()
            -- given
            file_template.setup({ rules = { sh = { { snippet = "script", filename = { "run*" } } } } })

            -- then
            support.blank_buffer(state, 3, "/p/bin/run-all.sh", "sh")
            assert.are.equal("script", file_template.resolve(3).snippet)
            support.blank_buffer(state, 4, "/p/bin/other.sh", "sh")
            assert.is_nil(file_template.resolve(4))
        end)

        it("returns nothing for a buffer without a context", function()
            support.blank_buffer(state, 3, "/p/notes.md", "markdown")

            local rule, ctx, language = file_template.resolve(3)

            assert.is_nil(rule)
            assert.is_nil(ctx)
            assert.is_nil(language)
        end)

        it("reports default rules that fail and still uses the rules of the user", function()
            -- given
            file_template.setup({ rules = { toy = { { snippet = "mine", filename = { "A*" } } } } })
            toy.rules = function()
                error("bad rules")
            end

            -- when
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
            local rule = file_template.resolve(3)

            -- then
            assert.are.equal("mine", rule.snippet)
            assert.are.equal(1, #state.notifications)
            assert.are.equal(vim.log.levels.ERROR, state.notifications[1].level)
            assert.matches("file%-template: rules failed for toy: .*bad rules", state.notifications[1].message)
        end)

        it("accepts a language module without rules and without a guard", function()
            -- given
            toy.rules = nil
            toy.enabled = nil
            support.blank_buffer(state, 3, "/p/skip.toy", "toy")

            -- then
            assert.is_nil(file_template.resolve(3))
            assert.are.same({}, state.notifications)
        end)
    end)

    describe("apply", function()
        it("expands the template of the matching rule with its choice", function()
            -- given
            file_template.setup({ rules = { toy = { { snippet = "mine", filename = { "A*" }, choice = 3 } } } })
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            local applied = file_template.apply({ bufnr = 3 })

            -- then
            assert.is_true(applied)
            assert.are.equal(1, #expand.calls)
            assert.are.equal("mine", expand.calls[1].trigger)
            assert.are.same({ choice = 3 }, expand.calls[1].opts)
            assert.are.equal("mine", vim.b[3].file_template_applied)
            assert.are.same({}, state.notifications)
        end)

        it("searches the template of the user, then the built-in ones, then the normal snippets", function()
            -- given
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            file_template.apply()

            -- then
            assert.are.same({ "toy-template", toy.templates, "toy" }, expand.calls[1].sources)
        end)

        it("has no built-in source for a filetype without a language module", function()
            -- given
            file_template.setup({ rules = { sh = { { snippet = "script" } } } })
            support.blank_buffer(state, 3, "/p/run.sh", "sh")

            -- when
            local applied = file_template.apply()

            -- then
            assert.is_true(applied)
            assert.are.same({ "sh-template", "sh" }, expand.calls[1].sources)
            assert.are.equal("script", vim.b[3].file_template_applied)
        end)

        it("has no built-in source for a language module without templates", function()
            -- given
            toy.templates = nil
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            file_template.apply()

            -- then
            assert.are.same({ "toy-template", "toy" }, expand.calls[1].sources)
        end)

        it("expands a given trigger without the rules and without the guard", function()
            -- given
            support.blank_buffer(state, 3, "/p/skip.toy", "toy")

            -- when
            local applied = file_template.apply({ trigger = "anything", choice = 2 })

            -- then
            assert.is_true(applied)
            assert.are.equal("anything", expand.calls[1].trigger)
            assert.are.same({ choice = 2 }, expand.calls[1].opts)
            assert.are.equal("anything", vim.b[3].file_template_applied)
        end)

        it("does nothing when the guard of the language says no", function()
            support.blank_buffer(state, 3, "/p/skip.toy", "toy")

            assert.is_false(file_template.apply())
            assert.are.same({}, expand.calls)
            assert.is_nil(vim.b[3].file_template_applied)
        end)

        it("does nothing when no rule matches", function()
            -- given
            toy.rules = function()
                return { { snippet = "default-a", filename = { "A*" } } }
            end
            support.blank_buffer(state, 3, "/p/Other.toy", "toy")

            -- then
            assert.is_false(file_template.apply())
            assert.are.same({}, expand.calls)
        end)

        it("does nothing for a buffer without a context", function()
            support.blank_buffer(state, 3, "/p/notes.md", "markdown")

            assert.is_false(file_template.apply({ trigger = "class" }))
            assert.are.same({}, expand.calls)
        end)

        it("does nothing for a buffer that is not the current one", function()
            -- given
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
            state.current_buf = 9

            -- then
            assert.is_false(file_template.apply({ bufnr = 3 }))
            assert.is_false(file_template.apply({ bufnr = 3, trigger = "mine" }))
            assert.are.same({}, expand.calls)
        end)

        it("warns and does not mark the buffer when the expansion fails", function()
            -- given
            expand.ok, expand.err = false, 'template snippet "default-a" not found in toy-template, toy'
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            local applied = file_template.apply()

            -- then
            assert.is_false(applied)
            assert.is_nil(vim.b[3].file_template_applied)
            assert.are.same(
                { 'file-template: template snippet "default-a" not found in toy-template, toy' },
                messages()
            )
            assert.are.equal(vim.log.levels.WARN, state.notifications[1].level)
        end)

        it("tells which template it applied when the call or the options ask for it", function()
            -- given
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            file_template.apply({ notify = true })

            -- then
            assert.are.same({ "file-template: applied 'default-a' to Alpha.toy" }, messages())
            assert.are.equal(vim.log.levels.INFO, state.notifications[1].level)
        end)

        it("tells it for every apply with the `notify` option", function()
            -- given
            file_template.setup({ notify = true })
            support.blank_buffer(state, 3, "/p/Other.toy", "toy")

            -- when
            file_template.apply()

            -- then
            assert.are.same({ "file-template: applied 'fallback' to Other.toy" }, messages())
        end)
    end)

    describe("candidates", function()
        it("lists the triggers of the user rules, then of the default rules, each one time", function()
            -- given
            file_template.setup({
                rules = {
                    toy = {
                        { snippet = "component", choice = 2, desc = "Config" },
                        { snippet = "component", choice = 3, desc = "Service" },
                        { snippet = "component", choice = 2, desc = "Config by package" },
                        { snippet = "fallback", desc = "Mine" },
                        { snippet = "plain" },
                    },
                },
            })
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- then
            assert.are.same({
                { trigger = "component", choice = 2, desc = "Config" },
                { trigger = "component", choice = 3, desc = "Service" },
                { trigger = "fallback", desc = "Mine" },
                { trigger = "plain", desc = "plain" },
                { trigger = "default-a", desc = "Default A" },
            }, file_template.candidates(3))
        end)

        it("does not need a matching rule or an enabled guard", function()
            support.blank_buffer(state, 3, "/p/skip.toy", "toy")

            assert.are.same({
                { trigger = "default-a", desc = "Default A" },
                { trigger = "fallback", desc = "fallback" },
            }, file_template.candidates())
        end)

        it("is empty for a buffer without a context", function()
            support.blank_buffer(state, 3, "/p/notes.md", "markdown")

            assert.are.same({}, file_template.candidates(3))
        end)
    end)

    describe("pick", function()
        local selection

        before_each(function()
            selection = nil
            vim.ui = {
                select = function(items, opts, on_choice)
                    selection = { items = items, opts = opts, on_choice = on_choice }
                end,
            }
        end)

        it("offers the candidates and applies the chosen one with a message", function()
            -- given
            file_template.setup({ rules = { toy = { { snippet = "component", choice = 3, desc = "Service" } } } })
            support.blank_buffer(state, 3, "/p/skip.toy", "toy")

            -- when
            file_template.pick()

            -- then
            assert.are.equal("File template", selection.opts.prompt)
            assert.are.equal(3, #selection.items)
            assert.are.equal("component      Service", selection.opts.format_item(selection.items[1]))
            assert.are.equal("fallback", selection.opts.format_item(selection.items[3]))

            -- when
            selection.on_choice(selection.items[1])

            -- then
            assert.are.equal("component", expand.calls[1].trigger)
            assert.are.same({ choice = 3 }, expand.calls[1].opts)
            assert.are.same({ "file-template: applied 'component' to skip.toy" }, messages())
        end)

        it("does nothing when the user cancels", function()
            -- given
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
            file_template.pick({ bufnr = 3 })

            -- when
            selection.on_choice(nil)

            -- then
            assert.are.same({}, expand.calls)
            assert.are.same({}, state.notifications)
        end)

        it("warns when the filetype has no templates", function()
            -- given
            support.blank_buffer(state, 3, "/p/notes.md", "markdown")

            -- when
            file_template.pick()

            -- then
            assert.is_nil(selection)
            assert.are.same({ "file-template: no templates registered for filetype: markdown" }, messages())
            assert.are.equal(vim.log.levels.WARN, state.notifications[1].level)
        end)
    end)

    describe("on_filetype", function()
        before_each(function()
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
        end)

        it("fills a blank buffer whose file is not on disk", function()
            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.equal(1, #expand.calls)
            assert.are.equal("default-a", expand.calls[1].trigger)
            assert.are.equal("default-a", vim.b[3].file_template_applied)
            assert.are.equal(1, #state.schedules)
        end)

        it("fills a blank buffer whose file is empty on disk", function()
            -- given
            vim.uv.fs_stat = function(path)
                return path == "/p/Alpha.toy" and { type = "file", size = 0 } or nil
            end

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.equal(1, #expand.calls)
        end)

        it("fills a buffer that has no lines at all", function()
            -- given
            state.buffer_lines[3] = {}

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.equal(1, #expand.calls)
        end)

        it("leaves a file that has content on disk, and a path that is a directory", function()
            for _, stat in ipairs({ { type = "file", size = 12 }, { type = "directory", size = 0 } }) do
                vim.uv.fs_stat = function()
                    return stat
                end

                file_template.on_filetype(3)
            end

            assert.are.same({}, expand.calls)
        end)

        it("leaves a buffer that is not blank, not normal or not writable", function()
            local changes = {
                function()
                    state.buffer_lines[3] = { "text" }
                end,
                function()
                    state.buffer_lines[3] = { "", "" }
                end,
                function()
                    state.loaded_buffers[3] = false
                end,
                function()
                    vim.bo[3].buftype = "nofile"
                end,
                function()
                    vim.bo[3].modifiable = false
                end,
                function()
                    vim.bo[3].readonly = true
                end,
                function()
                    vim.bo[3].modified = true
                end,
            }

            for index, change in ipairs(changes) do
                support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")
                change()

                file_template.on_filetype(3)

                assert.are.same({}, expand.calls, "change " .. index)
            end
        end)

        it("leaves a buffer that is not the current one", function()
            -- given
            state.current_buf = 9

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.same({}, expand.calls)
        end)

        it("leaves a buffer without a name and a buffer that is not valid", function()
            state.buffer_names[3] = ""
            file_template.on_filetype(3)
            file_template.on_filetype(false)

            assert.are.same({}, expand.calls)
        end)

        it("does not fill a buffer a second time", function()
            -- given
            vim.b[3].file_template_applied = "default-a"

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.same({}, expand.calls)
            assert.are.same({}, state.schedules)
        end)

        it("is off for a buffer with the `file_template_disabled` variable", function()
            -- given
            vim.b[3].file_template_disabled = true

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.same({}, expand.calls)
        end)

        it("is off with the global variable set to false", function()
            -- given
            vim.g.file_template_enabled = false

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.same({}, expand.calls)

            -- any other value keeps it on
            vim.g.file_template_enabled = true
            file_template.on_filetype(3)
            assert.are.equal(1, #expand.calls)
        end)

        it("is off with the `enabled` option set to false, but a manual apply works", function()
            -- given
            file_template.setup({ enabled = false })

            -- when
            file_template.on_filetype(3)

            -- then
            assert.are.same({}, expand.calls)
            assert.is_true(file_template.apply({ trigger = "default-a" }))
        end)

        it("says nothing by default", function()
            file_template.on_filetype(3)

            assert.are.same({}, state.notifications)
        end)
    end)

    describe("setup", function()
        --- Declare the toy language as a module that loads on demand, as the Java module is.
        local function declare_toy_module()
            package.preload["file-template.toy"] = function()
                require("file-template.lang").register(toy)
                return toy
            end
            lang.register_module("toy", "file-template.toy")
        end

        it("listens to the filetypes of the language modules and of the user rules", function()
            -- given
            declare_toy_module()

            -- when
            file_template.setup({ rules = { sh = { { snippet = "script" } }, toy = { { snippet = "mine" } } } })

            -- then
            assert.are.equal(1, #state.autocmds)
            assert.are.equal("FileType", state.autocmds[1].event)
            assert.are.same({ "java", "sh", "toy" }, support.sorted(state.autocmds[1].opts.pattern))
            assert.are.equal("FileTemplate", state.autocmds[1].opts.group)
            assert.are.same({ { name = "FileTemplate", opts = { clear = true } } }, state.augroups)
        end)

        it("listens to the language modules when the user gives no options", function()
            -- when
            file_template.setup()

            -- then
            assert.are.same({ "java" }, state.autocmds[1].opts.pattern)
            assert.are.same({ enabled = true, notify = false, rules = {} }, config.options)
        end)

        it("does not load a language module", function()
            file_template.setup()

            assert.is_nil(package.loaded["file-template.lang.java"])
        end)

        it("fills the buffer of the FileType event", function()
            -- given
            file_template.setup()
            support.blank_buffer(state, 3, "/p/Alpha.toy", "toy")

            -- when
            state.autocmds[1].opts.callback({ buf = 3 })

            -- then
            assert.are.equal("default-a", expand.calls[1].trigger)
        end)

        it("has an effect only at the first call", function()
            -- given
            file_template.setup({ notify = true })

            -- when
            file_template.setup({ notify = false, rules = { sh = { { snippet = "script" } } } })

            -- then
            assert.is_true(config.options.notify)
            assert.is_nil(config.options.rules.sh)
            assert.are.equal(1, #state.autocmds)
        end)

        describe(":FileTemplate", function()
            local command

            before_each(function()
                file_template.setup({
                    rules = {
                        toy = {
                            { snippet = "component", choice = 3 },
                            { snippet = "component", choice = 2 },
                            { snippet = "class" },
                        },
                    },
                })
                command = state.user_commands.FileTemplate
                support.blank_buffer(state, 3, "/p/skip.toy", "toy")
            end)

            it("takes one optional argument", function()
                assert.are.equal("?", command.opts.nargs)
            end)

            it("applies the given trigger with a message", function()
                -- when
                command.callback({ args = "record" })

                -- then
                assert.are.equal("record", expand.calls[1].trigger)
                assert.are.same({}, expand.calls[1].opts)
                assert.are.same({ "file-template: applied 'record' to skip.toy" }, messages())
            end)

            it("opens the picker without an argument", function()
                -- given
                local selection
                vim.ui = {
                    select = function(items)
                        selection = items
                    end,
                }

                -- when
                command.callback({ args = "" })

                -- then
                assert.are.equal(5, #selection)
                assert.are.same({}, expand.calls)
            end)

            it("completes the triggers of the candidates by prefix, each one time", function()
                -- given: two rules use `component`, the default rules add `default-a` and `fallback`
                assert.are.equal(5, #file_template.candidates())

                -- then
                assert.are.same({ "component", "class", "default-a", "fallback" }, command.opts.complete(""))
                assert.are.same({ "component", "class" }, command.opts.complete("c"))
                assert.are.same({ "class" }, command.opts.complete("cl"))
                assert.are.same({}, command.opts.complete("x"))
                assert.are.same({}, command.opts.complete("lass"))
            end)
        end)
    end)
end)
