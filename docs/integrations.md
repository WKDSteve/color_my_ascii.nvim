# Integrations

## Context menu

`color_my_ascii.integrations.menu` contributes context-aware entries in the context-menu entry shape. color_my_ascii.nvim has
**no** dependency on `menu` and never opens a context menu itself; a host —
typically your own `<RightMouse>` dispatcher — composes these entries into its
own menu:

```lua
local items = require("color_my_ascii.integrations.menu").items()
-- prepend or append `items` to your own menu table, then menu.open(composed)
```

The entries are built with ui.nvim's `ui.contextmenu`; without ui.nvim
`items()` returns an empty list. Entries appear in Markdown buffers only, mirroring where `:ColorMyAscii` and
`:Fence` are themselves active, and the `:Fence *` entries are further gated on
the cursor actually being inside a fenced block — so a right-click never offers a
fence action with nothing to apply it to. Opt out with `config.menu.enable`.

`integrations.ui_menu = false` keeps ui.nvim's right-click menu (`ui.menu`) from
showing the fly-out while `items()`/`submenu()` keep working for any other host.
The module also answers `enabled()` (`false` when that switch or `menu.enable`
is off), which is what `ui.menu` asks first.

```lua
integrations = { ui_menu = true }
```

## See also

- [Requirements](requirements.md) — ui.nvim, the context-menu host, is optional; the plugin runs fine without it.
