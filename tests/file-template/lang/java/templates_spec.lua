local support = require("file-template.support")

describe("file-template.lang.java.templates", function()
    local state
    local templates

    --- Lines of a built-in template for the file of the current buffer.
    local function render(trigger, path, choice)
        state.buffer_names[0] = path
        return support.render(templates[trigger], choice)
    end

    before_each(function()
        _, state = support.reset()
        require("file-template.lang.java")
        templates = require("file-template.lang.java.templates").build((support.luasnip()))
    end)

    it("has the seven plain templates, each under its own trigger", function()
        local triggers = {}
        for trigger, snippet in pairs(templates) do
            assert.are.equal(trigger, snippet.trigger)
            triggers[#triggers + 1] = trigger
        end

        assert.are.same(
            { "abstract", "class", "enum", "exception", "interface", "record", "test" },
            support.sorted(triggers)
        )
    end)

    describe("in a package", function()
        local path = "/p/app/src/main/java/com/acme/user/Account.java"

        it("renders class", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "public class Account {",
                "",
                "\t",
                "}",
            }, render("class", path))
        end)

        it("renders abstract", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "public abstract class Account {",
                "",
                "\t",
                "}",
            }, render("abstract", path))
        end)

        it("renders interface", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "public interface Account {",
                "",
                "\t",
                "}",
            }, render("interface", path))
        end)

        it("renders enum", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "public enum Account {",
                "",
                "\tVALUE;",
                "",
                "\t",
                "}",
            }, render("enum", path))
        end)

        it("renders record", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "public record Account() {",
                "",
                "\t",
                "}",
            }, render("record", path))
        end)

        it("renders exception with RuntimeException as the first choice", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "public class Account extends RuntimeException {",
                "",
                "\tpublic Account(String message) {",
                "\t\tsuper(message);",
                "\t}",
                "",
                "\tpublic Account(String message, Throwable cause) {",
                "\t\tsuper(message, cause);",
                "\t}",
                "",
                "\t",
                "}",
            }, render("exception", path))
        end)

        it("offers Exception and an own parent as the other choices of exception", function()
            assert.are.equal("public class Account extends Exception {", render("exception", path, 2)[3])
            assert.are.equal("public class Account extends ParentException {", render("exception", path, 3)[3])
        end)

        it("renders test with the JUnit import only", function()
            assert.are.same({
                "package com.acme.user;",
                "",
                "import org.junit.jupiter.api.Test;",
                "",
                "class AccountTest {",
                "",
                "\t@Test",
                "\tvoid shouldDoSomething() {",
                "\t\t",
                "\t}",
                "}",
            }, render("test", "/p/app/src/test/java/com/acme/user/AccountTest.java"))
        end)
    end)

    describe("package line", function()
        it("keeps a `java` part of the package", function()
            local lines = render("class", "/p/app/src/main/java/com/acme/java/util/Foo.java")

            assert.are.equal("package com.acme.java.util;", lines[1])
        end)

        it("uses the last source root of a nested module path", function()
            local lines = render("class", "/p/src/app/src/main/java/com/acme/Foo.java")

            assert.are.equal("package com.acme;", lines[1])
        end)

        it("is left out, with its empty line, in the default package", function()
            assert.are.same({
                "public class Main {",
                "",
                "\t",
                "}",
            }, render("class", "/p/app/src/main/java/Main.java"))
        end)

        it("is left out, with its empty line, outside a source root", function()
            assert.are.same({
                "public interface Foo {",
                "",
                "\t",
                "}",
            }, render("interface", "/p/scratch/Foo.java"))
            assert.are.equal("import org.junit.jupiter.api.Test;", render("test", "/p/scratch/FooTest.java")[1])
        end)
    end)

    it("reads the file of the buffer at each expansion, not when the templates are built", function()
        -- when
        local first = render("class", "/p/app/src/main/java/com/acme/First.java")
        local second = render("class", "/p/app/src/main/java/org/other/Second.java")

        -- then
        assert.are.same({ "package com.acme;", "", "public class First {" }, { first[1], first[2], first[3] })
        assert.are.same({ "package org.other;", "", "public class Second {" }, { second[1], second[2], second[3] })
    end)
end)
