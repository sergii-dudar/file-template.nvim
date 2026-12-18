local support = require("file-template.support")

describe("file-template.lang.java.rules", function()
    local java
    local matcher
    local rules

    --- Resolve the default rule for a Java file path.
    local function resolve(path)
        local ctx = { path = path, basename = vim.fn.fnamemodify(path, ":t:r") }
        for key, value in pairs(java.context(ctx)) do
            ctx[key] = value
        end
        local rule = matcher.first_match(rules, ctx)
        return rule and rule.snippet
    end

    before_each(function()
        support.reset()
        java = require("file-template.lang.java")
        matcher = require("file-template.matcher")
        rules = require("file-template.lang.java.rules")
    end)

    local cases = {
        -- test names, only in a test source set
        { "/p/src/test/java/com/acme/FooTest.java", "test" },
        { "/p/src/test/java/com/acme/FooTests.java", "test" },
        { "/p/src/test/java/com/acme/FooTestCase.java", "test" },
        { "/p/src/integrationTest/java/com/acme/FooIT.java", "test" },
        { "/p/src/it/java/com/acme/FooITCase.java", "class" },
        { "/p/src/testFixtures/java/com/acme/FooITCase.java", "test" },
        { "/p/src/main/java/com/acme/FooTest.java", "class" },
        { "/p/src/test/java/com/acme/Fixture.java", "class" },
        -- exception names and packages
        { "/p/src/main/java/com/acme/FooException.java", "exception" },
        { "/p/src/main/java/com/acme/FooError.java", "exception" },
        { "/p/src/main/java/com/acme/exception/Foo.java", "exception" },
        { "/p/src/main/java/com/acme/exceptions/Foo.java", "exception" },
        { "/p/src/main/java/com/acme/error/Foo.java", "exception" },
        { "/p/src/main/java/com/acme/errors/Foo.java", "exception" },
        { "/p/src/main/java/com/acme/errors/internal/Foo.java", "class" },
        -- enum packages
        { "/p/src/main/java/com/acme/enum/Color.java", "enum" },
        { "/p/src/main/java/com/acme/enums/Color.java", "enum" },
        { "/p/src/main/java/com/acme/enumeration/Color.java", "enum" },
        { "/p/src/main/java/com/acme/Enumerations/Color.java", "enum" },
        -- the name is a stronger sign than the package
        { "/p/src/main/java/com/acme/enums/BadColorException.java", "exception" },
        { "/p/src/test/java/com/acme/enums/ColorTest.java", "test" },
        -- all others
        { "/p/src/main/java/com/acme/service/UserService.java", "class" },
        { "/p/src/main/java/Main.java", "class" },
    }

    for _, case in ipairs(cases) do
        local path, expected = case[1], case[2]
        it(("uses `%s` for %s"):format(expected, path), function()
            assert.are.equal(expected, resolve(path))
        end)
    end

    it("ends with a catch-all rule", function()
        local last = rules[#rules]

        assert.are.same({ snippet = "class", desc = "Plain class" }, last)
    end)

    it("names only templates that the plugin has, and gives each rule a label", function()
        local templates = require("file-template.lang.java.templates").build((support.luasnip()))

        for index, rule in ipairs(rules) do
            assert.is_not_nil(templates[rule.snippet], "rule " .. index .. ": no built-in template " .. rule.snippet)
            assert.is_string(rule.desc, "rule " .. index)
            assert.is_nil(rule.choice, "rule " .. index)
        end
    end)
end)
