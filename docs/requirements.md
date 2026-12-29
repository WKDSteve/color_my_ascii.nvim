# Requirements

| | |
| --- | --- |
| Neovim | **0.11+** |
| [lib.nvim](https://github.com/WKDSteve/lib.nvim) | required — the `:ColorMyAscii` and `:Fence` command trees are built on it |

Optional, each detected at runtime and degrading to nothing when absent:

| | |
| --- | --- |
| A Treesitter Markdown parser | Sharper fence detection than the line-scan fallback — see [configuration.md](configuration.md) |
| [ui.nvim](https://github.com/WKDSteve/ui.nvim) | Backs `:ColorMyAscii hover`'s note popup, `:Fence export`'s confirm/input prompts, and the context-menu entries; popup and prompts fall back to a plain float / `vim.ui.*` when absent, the menu entries are left out |
| [pickers.nvim](https://github.com/WKDSteve/pickers.nvim) or [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim) | The list of `:ColorMyAscii schemes pick`: the engine set in pickers.nvim, else Telescope, else lib.nvim's own list |
| A formatter on `PATH` | `:Fence format` shells out to whatever the block's language declares |
| An interpreter on `PATH` | `:Fence run` starts the one configured for the block's language (`python3`, `node`, `lua`, ...) |

## See also

- [Installation & Quickstart](QUICKSTART.md) — plugin managers and load-trigger variants.
- [Integrations](integrations.md) — the context-menu integration.
