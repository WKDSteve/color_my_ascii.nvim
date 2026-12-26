# Glossary

The words this repository uses, explained as far as they matter here. It is not
a manual: each entry says what the term means in color_my_ascii.nvim and where
to read more. How to use the commands is in [commands.md](commands.md).

- [Blocks and detection](#blocks-and-detection)
- [Painting](#painting)
- [The `:Fence` toolkit and APIs](#the-fence-toolkit-and-apis)
- [Family plugins](#family-plugins)

## Blocks and detection

| Term | Meaning here | More |
| --- | --- | --- |
| **Fence, fence tag** | The delimiter line of a Markdown code block and the word behind it, for example `lua` or `ascii-c`. | [languages.md](languages.md#standard-fence-tag-support) |
| **ASCII block** | A fenced block this plugin colours: its tag starts with `ascii`, is listed in `fence_language_map`, or is empty (`treat_empty_fence_as_ascii`). | [HIGHLIGHTING.md](FEATURES/HIGHLIGHTING.md#automatic-ascii-block-detection) |
| **Language detection** | If the fence tag names no language, the block is assigned one by counting keywords that only one language has (`language_detection_threshold`). | [languages.md](languages.md) |
| **Comment ASCII block** | A block between `ascii` and `/ascii` comment lines in a code file. Off by default (`comment_ascii`). | [configuration.md](configuration.md#ascii-blocks-in-code-comments) |
| **Tree-sitter** | Optional. It finds the fenced blocks (`treesitter.block_detection`) and adds the syntax colours of the real grammar (`treesitter.syntax_highlight`). | [configuration.md](configuration.md#treesitter-integration) |

## Painting

| Term | Meaning here | More |
| --- | --- | --- |
| **Character group** | Characters that share one highlight: box drawing, blocks, arrows, symbols, operators. | [HIGHLIGHTING.md](FEATURES/HIGHLIGHTING.md#character-groups) |
| **Override** | A highlight pinned to one character. It replaces the colour of the character's group; a keyword that contains the character is painted on top. | [HIGHLIGHTING.md](FEATURES/HIGHLIGHTING.md#custom-highlights--overrides) |
| **Scheme** | A predefined set of colours, switched with `:ColorMyAscii schemes switch`. | [schemes.md](schemes.md) |
| **Function name detection** | `name(` is coloured as a function by its shape, without knowing the syntax of the language. | [HIGHLIGHTING.md](FEATURES/HIGHLIGHTING.md#function-name-detection) |
| **Fence-line highlighting** | The colour of the whole opening and closing line of a block (`fence_line_highlight`). | [configuration.md](configuration.md#fence-line-highlighting) |
| **Fence-content highlighting** | The background of the lines between them, by default a shade of the fence-line colour. | [configuration.md](configuration.md#fence-content-highlighting) |
| **Preset** | A named look of the fence-line highlight: `auto` (follows the colorscheme), `subtle`, `accent`, `underline`, `bar` or a theme name. | [configuration.md](configuration.md#presets) |
| **Visible range** | For very large buffers, only the rows around the window are painted (`visible_range`, off by default). | [configuration.md](configuration.md#default-configuration) |
| **Extmark** | The Neovim mark that carries the colour of a stretch of text. The text itself is not changed by painting. | [`:help extmarks`](https://neovim.io/doc/user/api/#api-extended-marks) |

## The `:Fence` toolkit and APIs

| Term | Meaning here | More |
| --- | --- | --- |
| **`:Fence`** | Commands for the block under the cursor in a Markdown buffer: export, run, format, edit in a split and more. | [commands.md](commands.md#fence-actions--fence-buffer-local-markdown) |
| **Align** | `:Fence align` widens box-drawing boxes to their widest row, so that the right edge is straight again. | [commands.md](commands.md#fence-actions--fence-buffer-local-markdown) |
| **ANSI yank** | `:Fence yank --ansi` copies a block with its colours as terminal escape codes. | [commands.md](commands.md#fence-actions--fence-buffer-local-markdown) |
| **Fence API** | The block detection of this plugin, for other plugins to call. | [api.md](api.md) |
| **Highlight read-back** | An API that returns the applied colours of a block as data. | [api.md](api.md#highlight-read-back-api-for-plugin-authors) |

## Family plugins

| Term | Meaning here | More |
| --- | --- | --- |
| **lib.nvim** | Shared base of the plugins of this family: command layer, notifications, file writes, progress. | [lib.nvim](https://github.com/WKDSteve/lib.nvim) |
| **ui.nvim** | Optional here. When it is installed, its kit (`ui.kit`) asks for the export path, confirms an overwrite and shows the hover float. | [ui.nvim](https://github.com/WKDSteve/ui.nvim) |
| **testing.nvim** | Test runner of this family; runs the specs headless. | [testing.nvim](https://github.com/WKDSteve/testing.nvim) |
