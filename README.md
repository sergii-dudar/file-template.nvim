# file-template.nvim

Fills a new empty file with a template: create `UserException.java`, and the buffer has the package line and the
exception class.

![New files from Neo-tree and from :e get their templates](demo/demo.gif)

## Features

- **Any way to create a file**: neo-tree, oil, a file manager, plain `:e`. The trigger is the buffer: it is empty,
  and its file is not on the disk or has zero bytes. The automatic template never changes a file that has content.
- **Templates are [LuaSnip](https://github.com/L3MON4D3/LuaSnip) snippets.** A rule names a snippet trigger, so the
  snippets that you have also work as file templates. The cursor stops in the template, with its jumps and
  choices active.
- **Ordered rules** select the template by the file name, the path or the package: `*Test` gets `test`, a file in
  a `*.util` package gets your `util` snippet.
- **Defaults for Java**: the package and the source set from the Maven or Gradle layout, and plain templates
  without a framework: `class`, `abstract`, `interface`, `enum`, `record`, `exception`, `test`.
- **Your rules come first.** They add to the default rules or replace them.
- **Any filetype**: a filetype needs only rules. A language module is optional.
- **`:FileTemplate`** applies a template by hand.

## Origin

This plugin is an extraction of working code from my personal Neovim config
([dotfiles](https://github.com/sergii-dudar/dotfiles/tree/master/nvim/.config/nvim)). I used this code there every day
before I moved it to its own repository.

## Requirements

- Neovim 0.13 (the version I use and test with).
- [LuaSnip](https://github.com/L3MON4D3/LuaSnip). It loads only when a template expands.

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
    "sergii-dudar/file-template.nvim",
    lazy = false, -- a small plugin; a file from the command line needs it at start
    opts = {},
},
```

`setup()` is necessary: it adds the autocmd and the command. Without options, a new Java file gets a template
from the default rules.

## Rules

```lua
opts = {
    rules = {
        java = {
            { snippet = "util", packages = { "*.util", "*.utils" } },
            { snippet = "component", filename = { "*Service" }, choice = 3, desc = "Spring @Service" },
            -- { snippet = "class" }, -- no matcher: matches all files, so the default rules are off
        },
        sh = {
            { snippet = "script" },
        },
    },
}
```

- The first rule that matches wins. Your rules come before the default rules of the language
  ([Java](lua/file-template/lang/java/rules.lua)).
- The matcher fields are `filename` (the name without the extension), `path`, `packages`, `source_set` and
  `when = function(ctx)`. All fields of a rule must match. One field can have several globs.
- A glob matches the full text: `*` is any text and `?` is one character. `*.util` matches `com.acme.util`, but
  not `com.acme.util.internal`.
- `choice` selects an entry of the first choice node of the snippet. `desc` is the label in the picker.
- `packages` and `source_set` need a language module (Java today).

All fields are in [lua/file-template/types.lua](lua/file-template/types.lua).

## Templates

The plugin searches a trigger in this order (Java as the example):

1. Your snippets of the LuaSnip filetype `java-template`. Put whole-file snippets there: they stay out of the
   completion.
2. The built-in templates.
3. Your `java` snippets.

Thus a `java-template` snippet with the trigger `class` replaces the built-in `class`.

## Commands and switches

- `:FileTemplate` opens a picker for the current buffer. `:FileTemplate record` applies one template. The
  template replaces the text of the buffer.
- `vim.g.file_template_enabled = false` stops the automatic templates. `vim.b.file_template_disabled = true` does
  the same for one buffer.
- `notify = true` in the options shows which template the plugin applied.

## Add a language module

A module is necessary only for more context (such as the package), a guard, default rules or built-in templates.

1. Add `lua/file-template/lang/<lang>/init.lua`. It returns a table with the fields of `file_template.Language`
   in [lua/file-template/types.lua](lua/file-template/types.lua), and calls
   `require("file-template.lang").register(M)` at its end.
2. Add the filetype to `language_modules` in `lua/file-template/lang.lua`.

## Tests

Run `busted` in the repo root. The specs use the shared test helper of reef.nvim. If reef.nvim is not in
`~/tools/nvim.projects/reef.nvim` or in the lazy.nvim folder, set `REEF_PATH` to its folder.

## Demo

`demo/render.sh` renders the GIF again with [VHS](https://github.com/charmbracelet/vhs). The tape
`demo/demo.tape` drives a real Neovim, with the keys of my config.

**Status: beta.** I use the plugin every day, and it has automated tests. The API can still change.
