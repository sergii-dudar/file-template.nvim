# file-template.nvim

Fills a **freshly created, still empty file** with a language template instead of
leaving a blank buffer behind, so creating `UserException.java` immediately gives
you an exception class with its package line.

Language-agnostic core + optional language modules (`lua/file-template/lang/<lang>/`).
Java is built in: package and source set detection, default rules and plain
templates.

## Requirements

- Neovim 0.10+
- [LuaSnip](https://github.com/L3MON4D3/LuaSnip): a template is a LuaSnip snippet

## Install

lazy.nvim:

```lua
{
    "sergii-dudar/file-template.nvim",
    event = "VeryLazy",
    opts = {},
}
```

`setup()` installs the autocmd and the `:FileTemplate` command. LuaSnip is loaded
only when a template is expanded.

## How it triggers

The trigger is the **buffer**, not the file manager, so every creation path works
the same way — neo-tree, fyler.nvim, oil, snacks explorer, yazi, plain `:e`:

`FileType` (for filetypes that have a language module or rules) → deferred check →
apply when all of the following hold:

- the buffer is the focused one, normal (`buftype == ""`), modifiable, unmodified
- the buffer is empty
- the file is missing or zero bytes on disk
- the `enabled(ctx)` guard of the language module passes (Java: file lives in a
  real `src/<set>/java/` source root and is not `package-info.java` /
  `module-info.java`)
- a rule matches

Re-opening an already filled file never re-applies, because the file is no longer
empty. `vim.b.file_template_applied` records the trigger that was used.

## Templates are LuaSnip snippets

A rule points at a **LuaSnip trigger**, not at template text. Nothing is
duplicated: the same snippet expands manually while typing and automatically into
a new file, and insert/choice nodes stay live — you land inside the template with
jumps ready.

A trigger is searched in this order (Java as the example):

1. `java-template` — your whole-file snippets, registered under this synthetic
   LuaSnip filetype so they do **not** pollute normal completion
2. the built-in templates of the plugin: `class`, `abstract`, `interface`, `enum`,
   `record`, `exception`, `test` (JUnit 5)
3. `java` — your regular snippets, reused as-is

So a `java-template` snippet of yours with the trigger `class` replaces the
built-in `class`.

## Configuring rules

Everything is driven by an ordered rule list per filetype. Your rules come first,
then the default rules of the language module
(`lua/file-template/lang/java/rules.lua`). First match wins, so a catch-all rule
at the end of your list switches the default rules off.

```lua
opts = {
    rules = {
        java = {
            { snippet = "util",      packages = { "*.util", "*.utils", "*.helper*" } },
            { snippet = "component", packages = { "*.service", "*.services" }, choice = 3 }, -- @Service
            { snippet = "test",      filename = { "*Test", "*Tests", "*IT" } },
            -- { snippet = "class" },                                              -- catch-all
        },
        -- a filetype without a language module works with rules alone
        sh = {
            { snippet = "script" },
        },
    },
}
```

Within a rule every matcher field present must match (AND); globs inside one field
are alternatives (OR). A rule without matcher fields is a catch-all.

| field        | matched against                            | case         |
| ------------ | ------------------------------------------ | ------------ |
| `packages`   | dotted package (`com.acme.user.service`)   | insensitive  |
| `filename`   | file name without extension                | sensitive    |
| `path`       | absolute file path                         | sensitive    |
| `source_set` | maven/gradle source set (`main`, `test`, …)| insensitive  |
| `when`       | `fun(ctx): boolean`                        | —            |

`packages` and `source_set` need a language module that resolves them (Java today).
`package` holds whatever notation the language uses — the core only glob-matches
a string. `filename`, `path` and `when` work for every filetype.

Extras: `choice` preselects an index on the template's **first** choice node, and
`desc` labels the entry in the picker.

Globs: `*` matches any characters (**dots included**), `?` matches exactly one.
Patterns are anchored on **both ends**, so a `*` is required on every open side —
and can be used on either side or both:

| glob | matches | does not match |
| ---- | ------- | -------------- |
| `*.listeners` | `com.acme.listeners`, `com.acme.kafka.listeners` | `com.acme.listeners.internal`, `com.acme.mylisteners`, `listeners` |
| `*.listeners.*` | `com.acme.listeners.internal` | `com.acme.listeners` |
| `*.listeners*` | both of the above, `com.acme.listenersX` | `listeners` |
| `*listeners` | `com.acme.mylisteners` | — |
| `listeners` | `listeners` (top-level package) | `com.acme.listeners` |
| `*.a.b.listeners` | `com.a.b.listeners` | `com.a.x.b.listeners` (segments must be adjacent) |

Prefer listing alternatives over one over-wide glob:
`packages = { "*.listeners", "*.listeners.*" }`.

## Manual use

- `:FileTemplate` — pick a template for the current buffer (with completion)
- `:FileTemplate <trigger>` — apply a specific one, e.g. `:FileTemplate interface`

## Disabling

```lua
vim.g.file_template_enabled = false   -- globally
vim.b.file_template_disabled = true   -- for one buffer
require("file-template").setup({ notify = true }) -- report what was applied
```

## Adding a language module

A module is needed only for language specific context (such as `package`), a
guard, default rules or built-in templates.

1. Create `lua/file-template/lang/<lang>/init.lua`. It sets `lang`, `filetypes`,
   optional `context` / `enabled` / `rules` / `templates` functions, and calls
   `require("file-template.lang").register(M)`.
2. Add the `filetype -> module` entry to `language_modules` in `lang.lua`
   (or call `require("file-template.lang").register_module(ft, module)`).

## Files

| file                     | purpose                                                    |
| ------------------------ | ---------------------------------------------------------- |
| `init.lua`               | autocmd + `:FileTemplate`, blank-buffer guards, apply/pick  |
| `config.lua`             | options                                                    |
| `lang.lua`               | filetype → language module, required lazily                |
| `matcher.lua`            | glob → Lua pattern, rule matching                          |
| `expand.lua`             | template lookup + LuaSnip expansion + choice preselect      |
| `types.lua`              | shared LuaLS annotations                                   |
| `lang/java/init.lua`     | Java package, source set, guard                            |
| `lang/java/rules.lua`    | default Java rules                                         |
| `lang/java/templates.lua`| built-in Java templates                                    |
