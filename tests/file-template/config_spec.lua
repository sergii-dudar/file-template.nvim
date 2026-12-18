local support = require("file-template.support")

describe("file-template.config", function()
    local config

    before_each(function()
        support.reset()
        config = require("file-template.config")
    end)

    it("has the defaults without setup()", function()
        assert.are.same({ enabled = true, notify = false, rules = {} }, config.options)
    end)

    it("puts the user options on top of the defaults", function()
        -- given
        local java_rules = { { snippet = "util", packages = { "*.util" } }, { snippet = "class" } }

        -- when
        config.setup({ notify = true, rules = { java = java_rules } })

        -- then
        assert.is_true(config.options.enabled)
        assert.is_true(config.options.notify)
        assert.are.same(java_rules, config.options.rules.java)
        assert.is_nil(config.options.rules.sh)
    end)

    it("keeps the function of a `when` rule field", function()
        -- given
        local when = function()
            return true
        end

        -- when
        config.setup({ rules = { sh = { { snippet = "script", when = when } } } })

        -- then
        assert.are.equal(when, config.options.rules.sh[1].when)
    end)

    it("replaces the options of an earlier setup() and leaves the defaults untouched", function()
        -- given
        config.setup({ enabled = false, rules = { java = { { snippet = "class" } } } })

        -- when
        config.setup()

        -- then
        assert.are.same({ enabled = true, notify = false, rules = {} }, config.options)
        assert.are.same({ enabled = true, notify = false, rules = {} }, config.defaults)
    end)

    it("does not share the rule table of the options with the defaults", function()
        -- when
        config.setup({ rules = { java = { { snippet = "class" } } } })
        config.options.rules.sh = { { snippet = "script" } }

        -- then
        assert.are.same({}, config.defaults.rules)
    end)

    it("does not share its tables with the defaults before setup()", function()
        -- when
        config.options.enabled = false
        config.options.rules.sh = { { snippet = "script" } }

        -- then
        assert.are.same({ enabled = true, notify = false, rules = {} }, config.defaults)
    end)
end)
