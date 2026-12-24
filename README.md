![color_my_ascii-nvim](assets/icons/color_my_ascii-nvim/png/color_my_ascii-nvim-128.png)

> **Beta stage — active development.** This repository is past its first shape and in
> active use, but the surface is not frozen: breaking changes are still possible. Pin a
> commit or tag if you depend on it.

# color_my_ascii.nvim

```
    ╔══════════════════════════════════════════╗
    ║   c o l o r _ m y _ a s c i i . n v i m   ║
    ║   ┌─┐ → ★ ┌─┐   function() end   ┌─┐      ║
    ╚══════════════════════════════════════════╝
```

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Neovim](https://img.shields.io/badge/Neovim-0.11%2B-57A143?logo=neovim&logoColor=white)](https://neovim.io)
[![Lua](https://img.shields.io/badge/Lua-5.1%2FLuaJIT-2C2D72?logo=lua&logoColor=white)](https://www.lua.org)
![Status](https://img.shields.io/badge/status-beta-orange)
[![wkd](https://img.shields.io/badge/wkd-family-c6ff3d)](https://wkdsteve.github.io/wkd/p/color_my_ascii/)

> Part of the [wkd](https://wkdsteve.github.io/wkd/) family — see this plugin's [page](https://wkdsteve.github.io/wkd/p/color_my_ascii/) on the site.

Highlighting for ASCII art in Markdown code blocks, with automatic language
detection, custom highlights and predefined color schemes, plus a few
literate-programming commands for the same blocks.

---

## Around it

> **[markdown.nvim](https://github.com/WKDSteve/markdown.nvim)** — structures
> the document around the block (TOC, folding, tables); this one paints what is
> inside the block.
>
> **[mdview.nvim](https://github.com/WKDSteve/mdview.nvim)** — the one real
> consumer of the highlight read-back API: it repaints the same colors in a
> browser preview, so the rendered page and the buffer agree.
>
> Both are soft: without them everything else works unchanged.
> [lib.nvim](https://github.com/WKDSteve/lib.nvim) is the one real
> dependency — see [Requirements](./docs/requirements.md).

---

## Documentation

Start at [docs/README.md](./docs/README.md) — what's where, and which question
each page answers.

### Getting started

- [Requirements](./docs/requirements.md) — Neovim version, the required lib.nvim dependency, and what's optional.
- [Installation & Quickstart](./docs/QUICKSTART.md) — plugin managers, the first coloured block, and typical configurations.

### Reference

- [Configuration](./docs/configuration.md) — full `setup()` reference, treesitter integration, fence-line and fence-content highlighting.
- [Commands](./docs/commands.md) — all user commands, the `:Fence` toolkit, and its configuration.
- [Supported languages](./docs/languages.md) — the 31 built-in languages and standard fence-tag support.
- [Fence API](./docs/api.md) — public APIs for plugin authors: fenced-block detection, and reading back the applied highlighting.
- [Color schemes](./docs/schemes.md) — built-in schemes and how to create your own.
- [Glossary](./docs/GLOSSARY.md) — what the terms used here mean, with references.
- [Bindings cheatsheet](./docs/BINDINGS.md) — every command, keymap and autocommand in one table.

### The rest

- [What you get](./docs/FEATURES/README.md) — the full capability catalog, grouped by theme: highlighting, languages, fences, schemes, tools.
- [Integrations](./docs/integrations.md) — the context-menu integration.
- [Troubleshooting](./docs/troubleshooting.md) — what `:checkhealth` reports, performance notes, and common issues.
- [Contributing](./docs/CONTRIBUTING.md) — dev setup (stylua/luacheck/CI), adding a language or a character group.
- [Tests](./TESTS/README.md) — how to run the headless suite, what it covers, and the behaviour currently pinned as a known bug.
- [Fixture](./TESTS/FIXTURE.md) — a Markdown file that exercises every feature, with [FIXTURE-CONFIG.md](./TESTS/FIXTURE-CONFIG.md) to turn them all on.
- [Changelog](./docs/CHANGELOG.md) — version history.
- Feedback — the [issue tracker](https://github.com/WKDSteve/color_my_ascii.nvim/issues) for bugs, features and usage questions; [discussions](https://github.com/WKDSteve/color_my_ascii.nvim/discussions) for anything more open-ended.

`:help color_my_ascii` is the same reference inside the editor.

---

## License

MIT — see [LICENSE](./LICENSE).

<!-- connections:begin (written by the app-icons tool of the workshop; change integrations.json there, not this block) -->
## Connections

![color_my_ascii.nvim: what it uses and what uses it](assets/graphs/color_my_ascii.nvim.png)

**Uses**

- [ui.nvim](https://github.com/WKDSteve/ui.nvim): color_my_ascii.nvim asks for an export path with the kit of ui.nvim (`ui.kit`) when it is installed. ([picture](assets/graphs/pair/color_my_ascii.nvim--ui.nvim.png))
- [lib.nvim](https://github.com/WKDSteve/lib.nvim): the shared base of the plugins.

**Used by**

- [data.nvim](https://github.com/WKDSteve/data.nvim): data.nvim asks color_my_ascii.nvim for the fenced block under the cursor and takes its language as the data format (`fences.block_at`). ([picture](assets/graphs/pair/data.nvim--color_my_ascii.nvim.png))
- [docmap.nvim](https://github.com/WKDSteve/docmap.nvim): In the detail pane of `:DocBrowse`, docmap.nvim hands fenced code blocks to color_my_ascii.nvim for highlighting. ([picture](assets/graphs/pair/docmap.nvim--color_my_ascii.nvim.png))
- [gitsuite.nvim](https://github.com/WKDSteve/gitsuite.nvim): The conflict feature of gitsuite.nvim filters out regions inside fenced blocks, using the fences of color_my_ascii.nvim (`color_my_ascii.api.fences`). ([picture](assets/graphs/pair/gitsuite.nvim--color_my_ascii.nvim.png))
- [markdown.nvim](https://github.com/WKDSteve/markdown.nvim): markdown.nvim lets color_my_ascii.nvim color the fenced code blocks (`fenced_scope.provider = "auto"`) and falls back to its own coloring without it. ([picture](assets/graphs/pair/markdown.nvim--color_my_ascii.nvim.png))
- [mdview.nvim](https://github.com/WKDSteve/mdview.nvim): mdview.nvim asks color_my_ascii.nvim which fences to color in the preview (`color_my_ascii.fences`). ([picture](assets/graphs/pair/mdview.nvim--color_my_ascii.nvim.png))
- [ui.nvim](https://github.com/WKDSteve/ui.nvim): The right-click menu of ui.nvim shows a Color My ASCII fly-out (only in a Markdown buffer) with the entries of color_my_ascii.nvim (`color_my_ascii.integrations.menu`) when it is installed. ([picture](assets/graphs/pair/ui.nvim--color_my_ascii.nvim.png))
<!-- connections:end -->
