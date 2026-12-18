-- Default Java rules: class-name / package matchers -> built-in template.
--
-- Plain Java only, no framework. These rules are evaluated AFTER the rules of the
-- user (`setup({ rules = { java = { ... } } })`), top-to-bottom, and the first
-- match wins. A catch-all rule at the end of the user list keeps all of them
-- unused.
--
-- Rule fields and glob syntax: see `file_template.Rule` in `file-template/types.lua`.
-- `filename` is the class name, which never contains a dot; `packages` is the
-- dotted package.

---@type file_template.Rule[]
return {
    -- `source_set` guards against a `*Test` named production class: the file must
    -- live in a test source set (`src/test/java`, `src/integrationTest/java`, ...),
    -- not in `src/main/java`.
    {
        snippet = "test",
        filename = { "*Test", "*Tests", "*TestCase", "*IT", "*ITCase" },
        source_set = { "*test*" },
        desc = "JUnit 5 test class",
    },
    { snippet = "exception", filename = { "*Exception", "*Error" }, desc = "Exception class" },
    { snippet = "enum", packages = { "*.enum", "*.enums", "*.enumeration", "*.enumerations" }, desc = "Enum" },
    {
        snippet = "exception",
        packages = { "*.exception", "*.exceptions", "*.error", "*.errors" },
        desc = "Exception class",
    },

    -- ── catch-all ───────────────────────────────────────────────────────────
    { snippet = "class", desc = "Plain class" },
}
