local helper = require("reef.spec_helper")
local support = require("file-template.support")

describe("file-template.expand", function()
    local expand
    local state
    local luasnip
    local calls
    local builtin
    local builtin_args
    local sources

    --- A built-in template source, as a language module gives it.
    local function builtin_source(given)
        table.insert(builtin_args, given)
        return builtin
    end

    before_each(function()
        _, state = support.reset()
        luasnip, calls = support.luasnip({
            ["java-template"] = { { trigger = "repository", from = "java-template" } },
            java = {
                { trigger = "util", from = "java" },
                { trigger = "class", from = "java" },
                { trigger = "repository", from = "java" },
            },
        })
        builtin = { class = { trigger = "class", from = "builtin" } }
        builtin_args = {}
        sources = { "java-template", builtin_source, "java" }

        helper.stub_module("luasnip", luasnip)
        package.preload["lazy"] = function()
            error("lazy.nvim is not installed")
        end
        expand = require("file-template.expand")

        state.current_buf = 7
        state.buffer_lines[7] = { "old text", "more" }
        state.cursor = { 2, 3 }
    end)

    after_each(function()
        helper.clear_stub_modules({ "luasnip", "lazy" })
        package.preload["lazy"] = nil
        package.preload["luasnip"] = nil
    end)

    --- Make `require("luasnip")` fail, as on a machine without LuaSnip.
    local function remove_luasnip()
        helper.unload("luasnip")
        package.preload["luasnip"] = function()
            error("LuaSnip is not installed")
        end
    end

    describe("find", function()
        it("takes a template of the user from the first source", function()
            -- when
            local snippet, module = expand.find(sources, "repository")

            -- then
            assert.are.equal("java-template", snippet.from)
            assert.are.equal(luasnip, module)
            assert.are.same({ "java-template" }, calls.get_snippets)
        end)

        it("takes a built-in template before a normal snippet with the same trigger", function()
            -- when
            local snippet = expand.find(sources, "class")

            -- then
            assert.are.equal("builtin", snippet.from)
            assert.are.same({ luasnip }, builtin_args)
        end)

        it("falls back to the last source", function()
            -- when
            local snippet = expand.find(sources, "util")

            -- then
            assert.are.equal("java", snippet.from)
            assert.are.same({ "java-template", "java" }, calls.get_snippets)
        end)

        it("searches the sources in the given order", function()
            assert.are.equal("java", expand.find({ "java", builtin_source, "java-template" }, "class").from)
            assert.are.equal("java", expand.find({ "java", "java-template" }, "repository").from)
        end)

        it("accepts a built-in source that returns nothing and a filetype without snippets", function()
            -- given
            local empty_source = function()
                return nil
            end

            -- then
            assert.are.equal("java", expand.find({ "sh-template", empty_source, "java" }, "util").from)
        end)

        it("returns nil with the LuaSnip module for an unknown trigger", function()
            -- when
            local snippet, module = expand.find(sources, "nope")

            -- then
            assert.is_nil(snippet)
            assert.are.equal(luasnip, module)
        end)

        it("returns nil without the module when LuaSnip is not installed", function()
            -- given
            remove_luasnip()

            -- when
            local snippet, module = expand.find(sources, "class")

            -- then
            assert.is_nil(snippet)
            assert.is_nil(module)
            assert.are.same({}, builtin_args)
        end)

        it("asks lazy.nvim to load LuaSnip before it reads the snippets", function()
            -- given
            local order = {}
            package.preload["lazy"] = nil
            helper.stub_module("lazy", {
                load = function(opts)
                    table.insert(order, { "lazy.load", opts })
                end,
            })
            local get_snippets = luasnip.get_snippets
            luasnip.get_snippets = function(filetype)
                table.insert(order, { "get_snippets", filetype })
                return get_snippets(filetype)
            end

            -- when
            expand.find(sources, "repository")

            -- then
            assert.are.same({
                { "lazy.load", { plugins = { "LuaSnip" } } },
                { "get_snippets", "java-template" },
            }, order)
        end)

        it("still finds the snippet when lazy.nvim fails to load LuaSnip", function()
            -- given
            package.preload["lazy"] = nil
            helper.stub_module("lazy", {
                load = function()
                    error("Plugin LuaSnip not found")
                end,
            })

            -- then
            assert.are.equal("java", expand.find(sources, "util").from)
        end)
    end)

    describe("exists", function()
        it("tells whether one of the sources has the trigger", function()
            assert.is_true(expand.exists(sources, "class"))
            assert.is_true(expand.exists(sources, "util"))
            assert.is_false(expand.exists(sources, "nope"))
        end)

        it("is false when LuaSnip is not installed", function()
            remove_luasnip()

            assert.is_false(expand.exists(sources, "class"))
        end)
    end)

    describe("expand", function()
        it("empties the current buffer and expands the snippet at its start", function()
            -- when
            local ok, err = expand.expand(sources, "class")

            -- then
            assert.is_true(ok)
            assert.is_nil(err)
            assert.are.same({ "" }, state.buffer_lines[7])
            assert.are.same({ 1, 0 }, state.cursor)
            assert.are.equal(1, #calls.snip_expand)
            assert.are.equal(builtin.class, calls.snip_expand[1].snippet)
            assert.are.same({ pos = { 0, 0 } }, calls.snip_expand[1].opts)
            assert.are.same({}, calls.set_choice)
        end)

        it("names every source when the trigger is unknown and leaves the buffer as it is", function()
            -- when
            local ok, err = expand.expand(sources, "nope")

            -- then
            assert.is_false(ok)
            assert.are.equal('template snippet "nope" not found in java-template, built-in templates, java', err)
            assert.are.same({ "old text", "more" }, state.buffer_lines[7])
            assert.are.same({ 2, 3 }, state.cursor)
            assert.are.same({}, calls.snip_expand)
        end)

        it("fails without a change when LuaSnip is not installed", function()
            -- given
            remove_luasnip()

            -- when
            local ok, err = expand.expand(sources, "class")

            -- then
            assert.is_false(ok)
            assert.are.equal("LuaSnip is not available", err)
            assert.are.same({ "old text", "more" }, state.buffer_lines[7])
        end)

        it("returns the error of a failed expansion", function()
            -- given
            luasnip.snip_expand = function()
                error("bad node")
            end

            -- when
            local ok, err = expand.expand(sources, "class")

            -- then
            assert.is_false(ok)
            assert.matches("bad node", err)
        end)

        it("preselects the choice when the snippet has an active choice node", function()
            -- given
            luasnip.choice_is_active = true

            -- when
            local ok = expand.expand(sources, "util", { choice = 3 })

            -- then
            assert.is_true(ok)
            assert.are.same({ 3 }, calls.set_choice)
        end)

        it("does not set a choice when no choice node is active", function()
            -- when
            local ok = expand.expand(sources, "util", { choice = 3 })

            -- then
            assert.is_true(ok)
            assert.are.same({}, calls.set_choice)
        end)

        it("does not set a choice when the rule has none", function()
            -- given
            luasnip.choice_is_active = true

            -- when
            expand.expand(sources, "util")

            -- then
            assert.are.same({}, calls.set_choice)
        end)

        it("still succeeds when the choice index does not exist", function()
            -- given
            luasnip.choice_is_active = true
            luasnip.set_choice = function()
                error("no such choice")
            end

            -- then
            assert.is_true(expand.expand(sources, "util", { choice = 9 }))
        end)
    end)
end)
