local support = require("file-template.support")

describe("file-template.matcher", function()
    local matcher

    before_each(function()
        support.reset()
        matcher = require("file-template.matcher")
    end)

    describe("to_pattern", function()
        it("anchors the pattern on both ends and translates * and ?", function()
            assert.are.equal("^.*%.listeners$", matcher.to_pattern("*.listeners"))
            assert.are.equal("^a.b$", matcher.to_pattern("a?b"))
            assert.are.equal("^listeners$", matcher.to_pattern("listeners"))
        end)

        it("escapes the magic characters of Lua patterns", function()
            assert.are.equal("^a%-b%+c$", matcher.to_pattern("a-b+c"))
            assert.are.equal("^%[x%]%(y%)%%%^%$$", matcher.to_pattern("[x](y)%^$"))
        end)
    end)

    describe("matches", function()
        local cases = {
            { "*.listeners", "com.acme.listeners", true },
            { "*.listeners", "com.acme.kafka.listeners", true },
            { "*.listeners", "com.acme.listeners.internal", false },
            { "*.listeners", "com.acme.mylisteners", false },
            { "*.listeners", "listeners", false },
            { "*.listeners.*", "com.acme.listeners.internal", true },
            { "*.listeners.*", "com.acme.listeners", false },
            { "*.listeners*", "com.acme.listeners", true },
            { "*.listeners*", "com.acme.listeners.internal", true },
            { "*.listeners*", "com.acme.listenersX", true },
            { "*.listeners*", "listeners", false },
            { "*listeners", "com.acme.mylisteners", true },
            { "listeners", "listeners", true },
            { "listeners", "com.acme.listeners", false },
            { "*.a.b.listeners", "com.a.b.listeners", true },
            { "*.a.b.listeners", "com.a.x.b.listeners", false },
            { "?oo", "Foo", true },
            { "?oo", "Fooo", false },
            { "?oo", "oo", false },
            { "*", "", true },
            { "a-b", "a-b", true },
            { "a.b", "axb", false },
        }

        for _, case in ipairs(cases) do
            local glob, value, expected = case[1], case[2], case[3]
            it(("%q %s %q"):format(glob, expected and "matches" or "does not match", value), function()
                assert.are.equal(expected, matcher.matches(value, glob))
            end)
        end

        it("never matches a nil value", function()
            assert.is_false(matcher.matches(nil, "*"))
        end)

        it("ignores the case only when asked", function()
            assert.is_true(matcher.matches("Com.Acme.UTIL", "*.util", true))
            assert.is_true(matcher.matches("com.acme.util", "*.UTIL", true))
            assert.is_false(matcher.matches("Com.Acme.UTIL", "*.util", false))
            assert.is_false(matcher.matches("Com.Acme.UTIL", "*.util"))
        end)
    end)

    describe("matches_any", function()
        it("counts a missing or empty glob list as a match, also for a nil value", function()
            assert.is_true(matcher.matches_any("anything", nil))
            assert.is_true(matcher.matches_any(nil, nil))
            assert.is_true(matcher.matches_any("anything", {}))
            assert.is_true(matcher.matches_any(nil, {}))
        end)

        it("takes one glob as a string", function()
            assert.is_true(matcher.matches_any("FooTest", "*Test"))
            assert.is_false(matcher.matches_any("Foo", "*Test"))
        end)

        it("matches when one of the alternatives matches", function()
            assert.is_true(matcher.matches_any("FooIT", { "*Test", "*IT" }))
            assert.is_false(matcher.matches_any("Foo", { "*Test", "*IT" }))
        end)

        it("does not match a nil value against globs", function()
            assert.is_false(matcher.matches_any(nil, { "*" }))
        end)

        it("passes the case flag to the alternatives", function()
            assert.is_true(matcher.matches_any("TEST", { "main", "test" }, true))
            assert.is_false(matcher.matches_any("TEST", { "main", "test" }, false))
        end)
    end)

    describe("rule_matches", function()
        local ctx

        before_each(function()
            ctx = {
                package = "com.acme.User.Service",
                basename = "UserServiceTest",
                path = "/p/app/src/test/java/com/acme/user/service/UserServiceTest.java",
                source_set = "integrationTest",
            }
        end)

        it("treats a rule without matcher fields as a catch-all", function()
            assert.is_true(matcher.rule_matches({ snippet = "class" }, ctx))
            assert.is_true(matcher.rule_matches({ snippet = "class" }, {}))
        end)

        it("matches packages and source sets without case, file names and paths with case", function()
            assert.is_true(matcher.rule_matches({ packages = { "*.user.service" } }, ctx))
            assert.is_true(matcher.rule_matches({ source_set = { "*test*" } }, ctx))
            assert.is_true(matcher.rule_matches({ filename = { "*Test" } }, ctx))
            assert.is_false(matcher.rule_matches({ filename = { "*test" } }, ctx))
            assert.is_true(matcher.rule_matches({ path = { "*/src/test/*" } }, ctx))
            assert.is_false(matcher.rule_matches({ path = { "*/SRC/test/*" } }, ctx))
        end)

        it("matches the file name against the name without the extension", function()
            assert.is_false(matcher.rule_matches({ filename = { "*.java" } }, ctx))
        end)

        it("needs every matcher field of the rule to match", function()
            assert.is_true(matcher.rule_matches({ filename = { "*Test" }, source_set = { "*test*" } }, ctx))
            assert.is_false(matcher.rule_matches({ filename = { "*Test" }, source_set = { "main" } }, ctx))
            assert.is_false(matcher.rule_matches({ filename = { "*IT" }, source_set = { "*test*" } }, ctx))
            assert.is_false(matcher.rule_matches({ packages = { "*.dto" }, filename = { "*Test" } }, ctx))
            assert.is_false(matcher.rule_matches({ path = { "*/main/*" }, filename = { "*Test" } }, ctx))
        end)

        it("does not match a field that the context does not have", function()
            assert.is_false(matcher.rule_matches({ packages = { "*" } }, { basename = "run" }))
            assert.is_false(matcher.rule_matches({ source_set = { "*" } }, { basename = "run" }))
        end)

        it("asks the `when` function last and gives it the context", function()
            local seen
            local rule = {
                filename = { "*Test" },
                when = function(given)
                    seen = given
                    return false
                end,
            }

            assert.is_false(matcher.rule_matches(rule, ctx))
            assert.are.equal(ctx, seen)

            rule.when = function()
                return true
            end
            assert.is_true(matcher.rule_matches(rule, ctx))
        end)

        it("does not ask `when` after a matcher field failed", function()
            local asked = false
            local rule = {
                filename = { "*IT" },
                when = function()
                    asked = true
                    return true
                end,
            }

            assert.is_false(matcher.rule_matches(rule, ctx))
            assert.is_false(asked)
        end)
    end)

    describe("first_match", function()
        local ctx = { basename = "FooTest", package = "com.acme.util" }

        it("returns the first rule that matches, in list order", function()
            local by_name = { snippet = "test", filename = { "*Test" } }
            local by_package = { snippet = "util", packages = { "*.util" } }

            assert.are.equal(by_name, matcher.first_match({ by_name, by_package, { snippet = "class" } }, ctx))
            assert.are.equal(by_package, matcher.first_match({ by_package, by_name, { snippet = "class" } }, ctx))
        end)

        it("skips the rules that do not match", function()
            local catch_all = { snippet = "class" }

            assert.are.equal(
                catch_all,
                matcher.first_match({ { snippet = "x", filename = { "*IT" } }, catch_all }, ctx)
            )
        end)

        it("returns nil when no rule matches or there are no rules", function()
            assert.is_nil(matcher.first_match({ { snippet = "x", filename = { "*IT" } } }, ctx))
            assert.is_nil(matcher.first_match({}, ctx))
            assert.is_nil(matcher.first_match(nil, ctx))
        end)
    end)
end)
