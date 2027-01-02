---@module 'color_my_ascii.integrations.menu'
---@brief Context-menu entries (soft, opt-in integration).
---@description
--- color_my_ascii.nvim does not depend on a menu plugin. It *provides* a
--- list of entries in the context-menu entry shape, built with
--- `ui.contextmenu`'s helpers, and a host — typically the user's own
--- RightMouse dispatcher — composes them into its own menu, e.g.:
--- >
---   local items = require("color_my_ascii.integrations.menu").items()
---   -- prepend/append `items` to your own menu table, then menu.open(composed)
--- <
--- Markdown buffers only, mirroring where `:ColorMyAscii`/`:Fence` are
--- themselves active (`:Fence` is registered buffer-local to markdown
--- buffers only). The `:Fence *` entries are further gated on the cursor
--- actually being inside a fenced block — the same check
--- `color_my_ascii.commands.fence.util.current_block()` runs before every
--- `:Fence` subcommand — so right-click never offers a fence action with
--- nothing under the cursor to apply it to. Opt-out via `config.menu.enable`.

local nerd = require('lib.nvim.ui.nerd_font')

local M = {}

---@internal
--- One glyph per entry, drawn in the renderer's icon column (`opts.icon`), never
--- in the label: a label that starts with spaces or a glyph indents its row past
--- every other one. ASCII fallback without a declared Nerd Font.
---@type table<string, string>
local ICON = {
  toggle = nerd.glyph('F0208', 'v'), -- eye
  scheme = nerd.glyph('F03D8', 'c'), -- palette
  hover = nerd.glyph('F02FC', 'i'), -- information-outline
  yank = nerd.glyph('F018F', 'y'), -- content-copy
  open = nerd.glyph('F03CC', 'o'), -- open-in-new
  run = nerd.glyph('F040A', '>'), -- play
  format = nerd.glyph('F0068', 'f'), -- auto-fix
  align = nerd.glyph('F0262', '|'), -- format-align-left
  unwrap = nerd.glyph('F0156', 'x'), -- close
  wrap = nerd.glyph('F0169', '{'), -- code-braces
  fly_out = nerd.glyph('F03D8', 'a'), -- palette
}

--- Lazily resolve the optional `ui.contextmenu` helper module. This integration is
--- a soft dependency (see module header): `ui.contextmenu` is only required
--- when a caller actually asks for the entries, so a host without it
--- installed never sees a `require` failure just from loading this module.
---@return table|nil
local function get_contextmenu()
  local ok, contextmenu = pcall(require, 'ui.contextmenu')
  if ok then
    return contextmenu
  end
  return nil
end

--- Whether a host that asks first (ui.nvim's `ui.menu`) may show this
--- plugin's fly-out: `integrations.ui_menu` is not false and the `menu` group
--- is not switched off. `items()`/`submenu()` themselves stay governed by
--- `menu` alone, so other hosts are unaffected by `ui_menu`.
---@return boolean
function M.enabled()
  local cfg = require('color_my_ascii.config').get()
  if (cfg.integrations or {}).ui_menu == false then
    return false
  end
  return (cfg.menu or {}).enable ~= false
end

--- Build the color_my_ascii.nvim menu entries for `bufnr`.
--- Returns an empty list when the integration is disabled, `ui.contextmenu`
--- isn't installed, or the buffer isn't markdown, so a host can safely
--- `vim.list_extend` it unconditionally.
---@param bufnr? integer defaults to the current buffer
---@return table[] items ui.nvim `Ui.ContextMenu.Item`s
function M.items(bufnr)
  local contextmenu = get_contextmenu()
  if not contextmenu then
    return {}
  end

  bufnr = bufnr or vim.api.nvim_get_current_buf()

  local cfg = require('color_my_ascii.config').get()
  local mcfg = cfg.menu or {}
  if mcfg.enable == false then
    return {}
  end
  if vim.bo[bufnr].filetype ~= 'markdown' then
    return {}
  end

  local _, block = require('color_my_ascii.commands.fence.util').current_block()
  local in_fence = block ~= nil

  local out = {}

  contextmenu.group(
    out,
    contextmenu.entry(true, 'Toggle ASCII highlighting', function()
      vim.cmd('ColorMyAscii toggle')
    end, nil, { icon = ICON.toggle }),
    contextmenu.entry(true, 'Switch color scheme', function()
      vim.cmd('ColorMyAscii schemes pick')
    end, nil, { icon = ICON.scheme }),
    contextmenu.entry(true, 'Highlight info for character under cursor', function()
      vim.cmd('ColorMyAscii hover')
    end, nil, { icon = ICON.hover })
  )

  contextmenu.group(
    out,
    contextmenu.entry(in_fence, 'Yank fence content', function()
      vim.cmd('Fence yank')
    end, nil, { icon = ICON.yank }),
    contextmenu.entry(in_fence, 'Open fence in split', function()
      vim.cmd('Fence open')
    end, nil, { icon = ICON.open }),
    contextmenu.entry(in_fence, 'Run fence content', function()
      vim.cmd('Fence run')
    end, nil, { icon = ICON.run })
  )

  contextmenu.group(
    out,
    contextmenu.entry(in_fence, 'Format fence', function()
      vim.cmd('Fence format')
    end, nil, { icon = ICON.format }),
    contextmenu.entry(in_fence, 'Straighten box-drawing edges (align)', function()
      vim.cmd('Fence align')
    end, nil, { icon = ICON.align }),
    contextmenu.entry(in_fence, 'Unwrap fence under cursor', function()
      vim.cmd('Fence unwrap')
    end, nil, { icon = ICON.unwrap })
  )

  -- Unlike the group above, `wrap` *creates* a fence around the current
  -- line/range -- it has no "already in a fence" precondition, so it is not
  -- gated on `in_fence` (see commands/fence/wrap.lua's M.wrap).
  contextmenu.group(
    out,
    contextmenu.entry(true, 'Wrap line in a fence', function()
      vim.cmd('Fence wrap')
    end, nil, { icon = ICON.wrap })
  )

  return out
end

--- Convenience: the color_my_ascii.nvim entries wrapped as a single nested
--- submenu entry, for hosts that prefer a "Color My ASCII ▸" fly-out
--- instead of inline entries. Returns nil when there is nothing to show.
---@param label? string submenu label (default "Color My ASCII")
---@param bufnr? integer
---@return table|nil item a ui.nvim `Ui.ContextMenu.Item`
function M.submenu(label, bufnr)
  local contextmenu = get_contextmenu()
  if not contextmenu then
    return nil
  end
  return contextmenu.submenu(label or 'Color My ASCII', M.items(bufnr), { icon = ICON.fly_out })
end

return M
