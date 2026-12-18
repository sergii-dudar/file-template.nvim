local support = require("file-template.support")

describe("file-template.lang.java", function()
    local java
    local lang

    before_each(function()
        support.reset()
        lang = require("file-template.lang")
        java = require("file-template.lang.java")
    end)

    it("registers itself for the java filetype", function()
        assert.are.equal("java", java.lang)
        assert.are.same({ "java" }, java.filetypes)
        assert.are.equal(java, lang.get("java"))
    end)

    describe("resolve_package", function()
        local cases = {
            { "/p/app/src/main/java/com/acme/user/UserService.java", "com.acme.user", "main" },
            { "/p/app/src/test/java/com/acme/FooTest.java", "com.acme", "test" },
            { "/p/app/src/integrationTest/java/com/acme/FooIT.java", "com.acme", "integrationTest" },
            -- a package that has a `java` part
            { "/p/app/src/main/java/com/acme/java/util/Foo.java", "com.acme.java.util", "main" },
            -- a module path that has `src` in it: the last source root wins
            { "/p/src/app/src/test/java/com/acme/FooTest.java", "com.acme", "test" },
            { "/p/src/main/java/old/src/it/java/com/acme/Foo.java", "com.acme", "it" },
            -- default package
            { "/p/app/src/main/java/Foo.java", "", "main" },
            { "/p/app/src/main/java/one/Foo.java", "one", "main" },
        }

        for _, case in ipairs(cases) do
            local path, expected_package, expected_set = case[1], case[2], case[3]
            it(("resolves %s"):format(path), function()
                local package, source_set = java.resolve_package(path)

                assert.are.equal(expected_package, package)
                assert.are.equal(expected_set, source_set)
            end)
        end

        it("returns nothing for a file outside a Java source root", function()
            for _, path in ipairs({
                "/p/scratch/Foo.java",
                "/p/app/src/main/kotlin/com/acme/Foo.java",
                "/p/app/src/java/com/acme/Foo.java",
                "/p/app/java/com/acme/Foo.java",
                "Foo.java",
            }) do
                local package, source_set = java.resolve_package(path)

                assert.is_nil(package, path)
                assert.is_nil(source_set, path)
            end
        end)
    end)

    describe("context", function()
        it("adds the package, the source set and the test flag", function()
            assert.are.same(
                { package = "com.acme.user", source_set = "main", is_test = false },
                java.context({ path = "/p/app/src/main/java/com/acme/user/UserService.java" })
            )
            assert.are.same(
                { package = "com.acme", source_set = "test", is_test = true },
                java.context({ path = "/p/app/src/test/java/com/acme/FooTest.java" })
            )
            assert.are.same(
                { package = "com.acme", source_set = "testFixtures", is_test = true },
                java.context({ path = "/p/app/src/testFixtures/java/com/acme/Foo.java" })
            )
        end)

        it("is not a test file outside a source root", function()
            assert.are.same({ is_test = false }, java.context({ path = "/p/scratch/Foo.java" }))
        end)
    end)

    describe("enabled", function()
        it("is on for a type file in a source root, also in the default package", function()
            assert.is_true(java.enabled({ package = "com.acme", basename = "Foo" }))
            assert.is_true(java.enabled({ package = "", basename = "Main" }))
        end)

        it("is off outside a source root", function()
            assert.is_false(java.enabled({ package = nil, basename = "Foo" }))
        end)

        it("is off for the files that hold no type", function()
            assert.is_false(java.enabled({ package = "com.acme", basename = "package-info" }))
            assert.is_false(java.enabled({ package = "", basename = "module-info" }))
        end)
    end)

    describe("rules", function()
        it("returns the default rule list", function()
            assert.are.equal(require("file-template.lang.java.rules"), java.rules())
        end)
    end)

    describe("templates", function()
        it("builds the built-in templates one time with the given LuaSnip module", function()
            -- given
            local luasnip = support.luasnip()
            local built = 0
            local snippet = luasnip.snippet
            luasnip.snippet = function(...)
                built = built + 1
                return snippet(...)
            end

            -- when
            local first = java.templates(luasnip)
            local count = built
            local second = java.templates(luasnip)

            -- then
            assert.are.equal(first, second)
            assert.are.equal(count, built)
            assert.are.equal("class", first.class.trigger)
        end)
    end)
end)
