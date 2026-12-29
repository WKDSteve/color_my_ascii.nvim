# Changelog

All notable changes to color_my_ascii.nvim will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Table of content

  - [[Unreleased]](#unreleased)
  - [[0.3.0] - 2026-12-24](#030---2026-12-24)
    - [Added](#added)
    - [Changed](#changed)
    - [Fixed](#fixed)
  - [[0.2.0] - 2025-12-16](#020---2025-12-16)
    - [Added](#added-1)
    - [Features](#features)
  - [[0.1.0] - Development](#010---development)
    - [Added](#added-2)
  - [Migration Guides](#migration-guides)
    - [Migrating from 0.2.0 to 0.3.0](#migrating-from-020-to-030)
  - [Deprecation Warnings](#deprecation-warnings)
  - [Contributors](#contributors)
  - [Support](#support)

---

## [Unreleased]

### Removed
- The options `debug_verbose` and `default_hl`, which did nothing. A configuration or scheme that still sets one is accepted without a warning.

### Changed

- **`:ColorMyAscii schemes pick` no longer needs Telescope.** The list is the engine set in pickers.nvim, else Telescope, else lib.nvim's own; the live preview is the same in each. Needs a lib.nvim (and pickers.nvim) with `on_move`. `commands.schemes.telescope_picker()` is now `pick_scheme()`; the old name still works.

### Fixed
- `:ColorMyAscii schemes pick` opened over an open list of itself: dismissing both brings back the scheme from before. The preview of the first list stayed. A scheme chosen in the upper list stays when the lower one is moved in and dismissed.
- `:ColorMyAscii schemes pick`: a scheme switched to (or a `setup()`) while the list is open stays when the list is dismissed. The one from before came back.
- `:Fence unwrap`: a fence behind a list marker (`` - ```sh ``) keeps the marker; it was deleted with the fence line.
- `:Fence lang`: only the language word is replaced; attributes behind it (`title="x"`, `{1,3}`) were deleted. A fence behind a list marker or in a quote can be changed, too.
- `:Fence yank`: an argument that is no writable register (a mistyped flag, `_`, `%`) is refused. It reported "yanked" and the text was nowhere to be found, or raised an error.
- `:ColorMyAscii check-fences`: no "No unmatched fenced code blocks" for a block that is still open: `~~~` is not closed by backticks, and a fence with a language closes nothing. Fences behind a list marker or in a quote are read, so `` - ```sh `` is no longer reported as unclosed.
- `enable_bracket_highlighting = false` leaves `()[]{}` plain. They stayed colored, because the operators group and every scheme listed them as well. This also shows in the schemes that switch the option off (`default`, `nord`, `catppuccin`, `solarized`). Brackets in a group or an override of your own keep their color. With the option on they have the color of the `operators` group.
- A keyword made of symbols (`:=` and `<-` in Go) has one color. Its second character showed the color of the operator.
- Function names: a name that is a keyword of another language (`process`, `display`, `new` in a C block) is colored as a function. It stayed plain.
- `default_text_hl`: the first character of a line keeps its own color. The muted text could be drawn over it, for example over the left edge of a box in the schemes that dim the text.
- `:ColorMyAscii schemes pick`: the chosen scheme is applied, and the selected one shows while the picker is open. The picker said "Applied scheme" and changed nothing. Closing it without a choice brings back the scheme from before.
- `:Fence open`: every `:w` replaces the block (the second one used to append the whole text again), `:e` / `:e!` no longer empties the split and ends the session, and a block or buffer that is gone is reported.
- `:Fence open`: `:w` no longer overwrites a block that was changed in the source buffer meanwhile. It warns and leaves the split modified; `:w!` overwrites. The same for a block that is gone, so `:wq` does not drop the text.
- `:Fence` in list items and quotes: the indent or `> ` in front of every line no longer goes to the interpreter, the formatter, the exported file or the register, and is put back when text returns to the block.
- `:Fence wrap` / `import` / `format` / `open`: text that holds a fence of its own gets longer fences around it.
- `:Fence export`: `--replace` after a late answer to the path prompt no longer replaces other lines; the link works with blanks in the path and stays in its list item; an existing file is replaced in one step; `--html` keeps a blank first line.
- `:Fence yank --ansi` / `export --html`: colors of the current text, and the ones on screen where highlights overlap.
- `:Fence export` / `import`: a completed path is read back as that very file: blanks as `\ ` (on Windows in quotes: `C:\tmp\ --open` is a directory and a flag there), a set `$NAME` / `%NAME%` in a file name as `\$NAME` / `\%NAME%` (not on Windows, where `\%NAME%` is a separator and the variable), `./` before `~`, a quote or `--`. Completion works inside of quotes, too.
- `:Fence export` / `import`: completion takes file and folder names literally, and leaves a `$NAME/` or `~/` in front as typed.
- `:Fence run` / `format`: work in a buffer whose directory does not exist.
- `:Fence run`: a program that ends after you went on to another window or buffer, or began to type, no longer takes the focus. Its split opens below the window of the block.
- `:Fence align`: combining marks and emoji sequences count as one character; a `|` in the text of a `│` box is no edge.
- `:Fence open` and `:Fence export --open` open the file by its real name, whatever characters it has.
- Help tags are generated in a checkout whose directory has special characters in its name, too.
- `:ColorMyAscii ensure-blank-lines`: no blank lines inside a block after a line such as `` ```code``` in a sentence `` or `` - ```sh ``. The line scanner and `check-fences` no longer take the former for a fence.
- A line with many repeated keywords, or one very long word, no longer freezes the editor or fills the memory.
- `` ```c++ `` and `` ```c# `` blocks get their own language instead of C.
- Switching schemes leaves nothing of the scheme before.
- One invalid highlight in `languages`, `groups` or `overrides` is left out instead of resetting the whole configuration.
- A buffer opened while the plugin is switched off is painted when it goes on again.
- `{count}%` works with the `fence_jump` mapping on `%`.
- `comment_ascii`: a sentence that starts with "ascii" opens no block; a new filetype is noticed at once.
- `inspect` / `hover` find characters such as `+` and `-` in their groups.
- Commands that change text say so in a `nomodifiable` buffer instead of raising.

---

## [0.3.0] - 2026-12-24

### Added
- `color_my_ascii.highlight` (`api/highlight.lua`): public, stable API for reading the applied highlighting back out as data — `runs_for_block(bufnr, block)` for the painted spans of a fenced block, `attrs_for_group(group)` for a group's resolved attributes (colors as `"#rrggbb"`, styles as booleans, `link=` chains followed, unset attributes left nil). Both read-only and side-effect free; a block this plugin has not painted reports no groups at all, which is the consumer's cue to fall back. Neither computation is new — `highlight_export` has done both for `:Fence export --html` and `:Fence yank --ansi` all along — but they are now a declared surface rather than internals. First consumer: [mdview.nvim](https://github.com/WKDSteve/mdview.nvim)'s `browser.highlighter = "nvim"`, which paints its browser preview with exactly what the buffer shows. See [api.md](api.md#highlight-read-back-api-for-plugin-authors).
- `fence_line_highlight.respect_indent` / `fence_content_highlight.respect_indent` (both default `true`): for an indented fenced block, start the delimiter/interior highlight at the block's own indent column (the opening fence's first backtick) on every row — closing fence and blank interior lines included — instead of painting from column 0. Set to `false` for the previous full-line behaviour.
- `fence_line_highlight.right_pad` / `fence_content_highlight.right_pad` (both default `1`, clamped 0–20): when `respect_indent` is on, hold this many screen columns between the fence background and the window's right edge so the highlight never quite touches the border. Recomputed on window resize; needs the buffer to be displayed in a window.
- `ColorScheme` autocommand that re-applies color_my_ascii's dynamically created (fixed-hex) ASCII-art highlight groups, so highlighting no longer goes stale after a `:colorscheme` switch (Neovim's implicit `hi clear` used to wipe them silently).
- Default keymap actions for the argument-less `:Fence` sub-commands: `fence_yank`, `fence_open`, `fence_run`, `fence_format`, `fence_select`, `fence_wrap`, `fence_unwrap`. Opt-in via `setup({ keymaps = {...} })` like the existing actions. See [BINDINGS.md](BINDINGS.md#keymaps).
- Development tooling: `.stylua.toml` (formatter config matching the existing style), `.luacheckrc` (linter config), and a `.github/workflows/lint.yml` CI workflow that runs `stylua --check` and `luacheck` on pushes and pull requests. See [Contributing](CONTRIBUTING.md#development).
- `fence_content_highlight`: full-width background highlight of a fenced block's interior (blank lines and trailing whitespace included), on by default, shaded from the resolved `fence_line_highlight` color
- `fence_jump` keymap action / `:ColorMyAscii fence-jump`: `%`-style jump between a fence's opening and closing delimiter, falling back to the built-in `%` elsewhere
- `config.languages`: extension point for adding a custom language from `setup()` without a `languages/*.lua` file in the plugin itself; merges into the built-in set (same-name entries replace a built-in wholesale), invalid entries are skipped with a warning. Calling `setup()` again re-highlights already-open buffers immediately (simple hot-reload).
- `:Fence export --html` / `:Fence yank --ansi`: export or copy a fenced block's *applied* color_my_ascii highlighting (not just plain text) as a standalone HTML document or 24-bit ANSI escape codes, via the new `highlight_export.lua` module.
- `:ColorMyAscii hover` (+ opt-in `hover` keymap action): float showing the applied highlight, config-level group/override, and keyword-language info for the character under the cursor; also copies the same text to a register for pasting into a bug report.
- `:Fence align` (+ opt-in `fence_align` keymap action): straightens simple box-drawing boxes whose right edge has drifted after hand-editing, widening each box to its own widest row so content is only ever padded, never cut off. Directory-tree connectors and anything that isn't a clean rectangle are left untouched. Algorithm in the new `box_align.lua`.
- `config.comment_ascii`: opt-in detection/highlighting of explicitly-marked ASCII blocks inside code comments outside markdown (`-- ascii` … `-- /ascii`, using the buffer's own line-comment prefix), activating the plugin on the configured non-markdown filetypes. Highlighting only - the `:Fence` toolkit and fence-line/fence-content background highlighting remain markdown-only.

---

### Changed
- Removed the `custom_groups` option and its `ColorMyAscii.CustomGroup` type from the LuaLS annotations. It was never read anywhere, so setting it had no effect; use `overrides` (character to highlight group) or `languages` instead.
- `plugin/color_my_ascii.lua` no longer calls `setup()` at load. The 31 `languages/*.lua` are loaded by the first `setup()`: the user's own, or a default one that `ensure_setup()` runs when the first markdown buffer is attached (or `highlight_buffer` is called). So a user `setup(opts)` is no longer preceded by a redundant default one. Startup code reads flags through the new `config.peek()` without building the store.
- **Breaking:** the separate commands are subcommands of `:ColorMyAscii` now, see [Migrating from 0.2.0 to 0.3.0](#migrating-from-020-to-030).
- **Breaking:** [lib.nvim](https://github.com/WKDSteve/lib.nvim) is a required dependency, and Neovim 0.11 the minimum.
- Fenced blocks of the known languages (`fence_language_map`: `lua`, `python`, `bash`, ...) are highlighted as well, not only `ascii` ones, and the fence lines and the interior of every block get a background.

---

### Fixed
- Fixed `cache_manager.setup_auto_cleanup()` leaking a new `uv` timer on every call instead of replacing the previous one. Same root cause as the `groups`/`languages` re-glob entry below: `plugin/color_my_ascii.lua` calls `setup()` eagerly with defaults, then a lazy-manager `opts`-driven config call runs it again with the real options — by design, see `init.lua`'s own comment on that. Every other piece `setup()` re-registers (autocmds, the debounce-cleanup autocmd) already cleared its previous registration first; the cache-cleanup timer did not, so each additional `setup()` call (a second lazy-manager pass, or a config reload) left one more 30-second cleanup timer running for the rest of the session, all doing the same redundant sweep. `setup_auto_cleanup()` now stops and closes a still-running timer before starting a new one.
- Fixed `setup()` re-globbing and re-`require`-ing every file under `groups/` and `languages/` on every call. `plugin/color_my_ascii.lua` calls `setup()` eagerly with no options before any buffer setup; a user's own `config = function() require('color_my_ascii').setup({...}) end` then called it again, redoing that disk I/O and module loading a second time on every single startup even though the bundled groups/languages never depend on user options. The load is now cached after the first call; merging user options, resolving highlights and rebuilding the lookup tables still happens on every `setup()` call, since those *do* depend on the passed options.
- `comment_ascii` colored the comment prefix instead of the art behind it.
- `:ColorMyAscii ensure-blank-lines` inserted blank lines into a block that contains shorter fences.
- Without Treesitter block detection, a shorter fence inside a block shifted the highlighting below it by one row.
- `:Fence run` / `:Fence format` report a program that is not installed instead of showing a stack trace.

---

## [0.2.0] - 2025-12-16

### Added
- Initial release
- State-based fence parser for accurate block detection
- Support for tilde fences (`~~~`) in addition to backticks
- `ColorMyAsciiCheckFences` command to detect unmatched code blocks
- Comprehensive nil-safety checks throughout parser
- Support for tracking all code blocks (not just ASCII) to prevent false detection
- Improved EOF handling with warnings for unclosed blocks
- Automatic detection of ASCII code blocks in Markdown files
- Support for 10 programming languages (C, C++, Lua, Go, Rust, TypeScript, Python, Bash, Zig, LLVM IR)
- 5 predefined character groups (Box-Drawing, Blocks, Arrows, Symbols, Operators)
- Intelligent language detection via explicit markers, heuristics, and buffer context
- Custom highlight support with RGB/Hex colors
- 5 predefined color schemes (Default, Matrix, Nord, Gruvbox, Dracula)
- Function name detection (heuristic-based)
- Bracket highlighting (parentheses, square brackets, curly braces)
- Inline code highlighting (`` `...` ``)
- Empty fence support (`treat_empty_fence_as_ascii` option)
- Default text highlighting for dimmed normal text in blocks
- Health check (`:checkhealth color_my_ascii`)
- User commands:
  - `:ColorMyAscii` - Manual highlighting
  - `:ColorMyAsciiToggle` - Toggle plugin on/off
  - `:ColorMyAsciiDebug` - Show debug information
- Vim help documentation (`:h color_my_ascii`)

---

### Features
- Non-intrusive highlighting using Neovim extmarks
- Modular language and group definitions
- Debounced updates (100ms delay)
- Efficient O(1) character and keyword lookup
- UTF-8 aware parsing
- Lazy loading for Markdown files
- Property-based configuration system
- Empty fences (```` ``` ````) are interpreted by context (opening vs closing)

---

## [0.1.0] - Development

### Added
- Initial development version
- Basic ASCII art detection
- Simple character highlighting
- Keyword support

---

## Migration Guides

### Migrating from 0.2.0 to 0.3.0

1. Add `WKDSteve/lib.nvim` to the dependencies of the plugin spec, see [QUICKSTART.md](QUICKSTART.md#installation).
2. Commands in mappings and scripts:

| 0.2.0 | 0.3.0 |
|---|---|
| `:ColorMyAsciiToggle` | `:ColorMyAscii toggle` |
| `:ColorMyAsciiDebug` | `:ColorMyAscii debug` |
| `:ColorMyAsciiCheckFences` | `:ColorMyAscii check-fences` |
| `:ColorMyAsciiShowConfig` | `:ColorMyAscii show-config` |
| `:ColorMyAsciiListSchemes` | `:ColorMyAscii schemes list` |
| `:ColorMyAsciiSwitchScheme {name}` | `:ColorMyAscii schemes switch {name}` |
| `:ColorMyAsciiSchemes` | `:ColorMyAscii schemes pick` |
| `:ColorMyAsciiEnsureBlankLines` | `:ColorMyAscii ensure-blank-lines` |

3. To keep the look of 0.2.0 (no background, only `ascii` and untagged fences are colored):

```lua
opts = {
  fence_line_highlight = { enable = false },
  fence_content_highlight = { enable = false },
}
```

`fence_language_map` is merged with the built-in map, so single languages cannot be taken out of it.

---

## Deprecation Warnings

None currently.

---

## Contributors

Special thanks to all contributors who helped make this plugin better!

- Community feedback and bug reports

---

## Support

- **Issues**: [GitHub Issues](https://github.com/WKDSteve/color_my_ascii.nvim/issues)
- **Discussions**: [GitHub Discussions](https://github.com/WKDSteve/color_my_ascii.nvim/discussions)

---

