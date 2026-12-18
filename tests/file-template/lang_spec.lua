local support = require("file-template.support")

describe("file-template.lang", function()
    local lang
    local state
    local loads

    --- Make `require(name)` run a loader, as a real language module file does.
    local function preload(name, loader)
        package.loaded[name] = nil
        package.preload[name] = function()
            loads[name] = (loads[name] or 0) + 1
            return loader()
        end
    end

    before_each(function()
        _, state = support.reset()
        loads = {}
        lang = require("file-template.lang")
    end)

    after_each(function()
        for _, name in ipairs({ "file-template.toy", "file-template.broken", "file-template.silent" }) do
            package.preload[name] = nil
            package.loaded[name] = nil
        end
    end)

    it("knows the Java filetype without loading the Java module", function()
        assert.are.same({ "java" }, lang.filetypes())
        assert.is_true(lang.has("java"))
        assert.is_false(lang.has("toy"))
        assert.is_nil(package.loaded["file-template.lang.java"])
        assert.are.same({}, lang.all())
    end)

    it("loads the Java module at the first get() and returns the same table after it", function()
        -- when
        local java = lang.get("java")

        -- then
        assert.are.equal("java", java.lang)
        assert.are.equal(java, package.loaded["file-template.lang.java"])
        assert.are.equal(java, lang.get("java"))
        assert.are.same({ java = java }, lang.all())
    end)

    it("registers a language for each of its filetypes", function()
        -- given
        local web = { lang = "web", filetypes = { "javascript", "typescript" } }

        -- when
        lang.register(web)

        -- then
        assert.are.equal(web, lang.get("javascript"))
        assert.are.equal(web, lang.get("typescript"))
        assert.is_true(lang.has("typescript"))
        assert.is_nil(lang.get("lua"))
    end)

    it("accepts a language without filetypes", function()
        lang.register({ lang = "none" })

        assert.are.same({}, lang.all())
    end)

    it("loads a declared module one time, at the first get() of its filetype", function()
        -- given
        local toy = { lang = "toy", filetypes = { "toy" } }
        preload("file-template.toy", function()
            require("file-template.lang").register(toy)
            return toy
        end)

        -- when
        lang.register_module("toy", "file-template.toy")

        -- then
        assert.are.same({ "java", "toy" }, support.sorted(lang.filetypes()))
        assert.is_true(lang.has("toy"))
        assert.is_nil(loads["file-template.toy"])

        assert.are.equal(toy, lang.get("toy"))
        assert.are.equal(toy, lang.get("toy"))
        assert.are.equal(1, loads["file-template.toy"])
        assert.are.same({}, state.notifications)
    end)

    it("returns nil for a filetype without a module and says nothing", function()
        assert.is_nil(lang.get("markdown"))
        assert.is_nil(lang.get(""))
        assert.are.same({}, state.notifications)
    end)

    it("reports a module that fails to load and returns nil", function()
        -- given
        preload("file-template.broken", function()
            error("boom")
        end)
        lang.register_module("broken", "file-template.broken")

        -- when
        local language = lang.get("broken")

        -- then
        assert.is_nil(language)
        assert.are.equal(1, #state.notifications)
        assert.are.equal(vim.log.levels.ERROR, state.notifications[1].level)
        assert.matches("file%-template: failed to load file%-template%.broken: .*boom", state.notifications[1].message)
    end)

    it("returns nil for a module that loads but does not register itself", function()
        -- given
        preload("file-template.silent", function()
            return {}
        end)
        lang.register_module("silent", "file-template.silent")

        -- then
        assert.is_nil(lang.get("silent"))
        assert.are.same({}, state.notifications)
    end)
end)
