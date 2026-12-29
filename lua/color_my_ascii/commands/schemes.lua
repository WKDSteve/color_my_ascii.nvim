---@module 'color_my_ascii.commands.schemes'
--- Scheme management commands

local M = {}

local notify = require('lib.nvim.notify').create('[color_my_ascii]')

--- Available scheme names, sorted. Sourced from `scheme_loader`'s registry so
--- this stays in step with `schemes/*.lua` instead of being a second list to
--- keep updated by hand.
---@type string[]
local SCHEME_NAMES = require('color_my_ascii.scheme_loader').get_available_schemes()

--- Get list of scheme names
---@return string[]
function M.get_scheme_names()
  return vim.deepcopy(SCHEME_NAMES)
end

--- The options `apply_scheme` passed to `setup()` last, and the user's own ones
--- they were built from.
---@type table|nil, table|nil
local applied, own_opts

--- Apply `scheme_tbl` on top of what the user passed to their own `setup()`:
--- just the scheme table would reset every option it doesn't mention --
--- fence_line_highlight, comment_ascii, custom languages, treesitter, menu,
--- keymaps, and so on (LUA-87).
---
--- Not on top of the *current* configuration: that one still holds the scheme
--- before, and whatever the new one doesn't set (nord's `overrides`, the
--- characters matrix gives its groups, a `default_text_hl`) would stay, for this
--- switch and all after it.
---@internal
---@param scheme_tbl table
---@param name? string Scheme name to record on the merged config
local function apply_scheme(scheme_tbl, name)
  local last = require('color_my_ascii.config').last_opts()
  if last ~= applied then
    own_opts = last -- the user called setup() since the last switch
  end
  local merged = vim.tbl_deep_extend('force', own_opts or {}, scheme_tbl)
  merged.scheme = name
  applied = merged
  require('color_my_ascii').setup(merged)
end

--- Paint every managed buffer again, with the configuration now in force.
---@internal
local function rehighlight()
  local state = require('color_my_ascii').get_state()
  for bufnr, _ in pairs(state.buffers) do
    require('color_my_ascii').highlight_buffer(bufnr)
  end
end

--- List all available schemes
function M.list_schemes()
  local lines = {}
  lines[#lines + 1] = '=== Available Color Schemes ==='
  lines[#lines + 1] = ''

  for _, name in ipairs(SCHEME_NAMES) do
    local scheme = require('color_my_ascii.schemes.' .. name)

    lines[#lines + 1] = string.format('• %s', name)

    -- Show enabled features
    local features = {}
    if scheme.enable_keywords then
      features[#features + 1] = 'keywords'
    end
    if scheme.enable_function_names then
      features[#features + 1] = 'functions'
    end
    if scheme.enable_bracket_highlighting then
      features[#features + 1] = 'brackets'
    end
    if scheme.enable_inline_code then
      features[#features + 1] = 'inline'
    end

    if #features > 0 then
      lines[#lines + 1] = string.format('  Features: %s', table.concat(features, ', '))
    end
  end

  lines[#lines + 1] = ''
  lines[#lines + 1] = 'Usage: :ColorMyAscii schemes switch <name>'
  lines[#lines + 1] = '   or: :ColorMyAscii schemes pick'

  notify.info(table.concat(lines, '\n'))
end

--- Switch to a different scheme
---@param name string Scheme name
function M.switch_scheme(name)
  if name == '' then
    notify.error('Usage: :ColorMyAscii schemes switch <name>')
    return
  end

  -- Validate scheme exists
  local found = false
  for _, scheme_name in ipairs(SCHEME_NAMES) do
    if scheme_name == name then
      found = true
      break
    end
  end

  if not found then
    notify.error(string.format('Unknown scheme: %s', name))
    notify.info('Available: ' .. table.concat(SCHEME_NAMES, ', '))
    return
  end

  -- Load scheme
  local ok, scheme = pcall(require, 'color_my_ascii.schemes.' .. name)
  if not ok then
    notify.error(string.format('Failed to load scheme: %s', name))
    return
  end

  -- Apply scheme
  apply_scheme(scheme, name)

  rehighlight()

  notify.info(string.format('Switched to scheme: %s', name))
end

---@class ColorMyAscii.SchemeEntry
---@field name string
---@field features string Its enabled features, in short.
---@field scheme table

--- What a list has put on screen, nil: nothing. One for all lists: a list can be opened over another one, and not every
--- engine tells the end of the one below.
---@type { list: table, name: string, opts: table }|nil
local preview

---@type { opts: table|nil, applied: table|nil, own_opts: table|nil }|nil what was in force before any preview
local before

--- Pick a scheme from a list: the one under the cursor shows while the list is open, `<CR>` keeps it, a dismissal
--- brings back the one from before. The list is the user's choice in pickers.nvim, else Telescope, else lib.nvim's own.
function M.pick_scheme()
  local pick = require('lib.nvim.pick')

  local entries = {} ---@type ColorMyAscii.SchemeEntry[]
  for _, name in ipairs(SCHEME_NAMES) do
    local scheme = require('color_my_ascii.schemes.' .. name)

    local features = {}
    if scheme.enable_keywords then
      features[#features + 1] = 'kw'
    end
    if scheme.enable_function_names then
      features[#features + 1] = 'fn'
    end
    if scheme.enable_bracket_highlighting then
      features[#features + 1] = 'br'
    end
    if scheme.enable_inline_code then
      features[#features + 1] = 'in'
    end

    entries[#entries + 1] = { name = name, features = table.concat(features, ' '), scheme = scheme }
  end

  local config = require('color_my_ascii.config')
  local mine = {}

  --- Show a scheme. Skipped for the one already on screen (PERF-93): this is the plugin's most expensive operation end
  --- to end (full config merge, all lookup tables rebuilt, every managed buffer re-parsed).
  ---@param entry ColorMyAscii.SchemeEntry
  local function show(entry)
    -- What a dismissal goes back to: the options in force, and what the next switch builds on. Not a preview, unless
    -- somebody has set the options since; and not from when the list opened: a list over it can have chosen since.
    local last = config.last_opts()
    if not preview or preview.opts ~= last then
      preview = nil
      before = { opts = last, applied = applied, own_opts = own_opts }
    end
    if preview and preview.name == entry.name then
      preview.list = mine
      return
    end
    local ok, err = pcall(apply_scheme, entry.scheme, entry.name)
    -- a scheme that fails halfway is taken back, too
    preview = { list = mine, name = entry.name, opts = config.last_opts() }
    if not ok then
      error(err, 0)
    end
    rehighlight()
  end

  local list, reason = pick.list({
    engine = pick.auto({ 'telescope', 'kit' }),
    title = 'Color Schemes',
    items = entries,
    marks = false,
    key = function(entry)
      return entry.name
    end,
    text = function(entry)
      return entry.name
    end,
    format = function(entry)
      return string.format('%-10s  %s', entry.name, entry.features)
    end,
    on_move = function(entry)
      -- nil: nothing matches what is typed, the last scheme stays on screen
      if entry then
        show(entry)
      end
    end,
    on_select = function(entry)
      show(entry)
      preview = nil -- chosen: what the next preview goes back to
      notify.info(string.format('Applied scheme: %s', entry.name))
    end,
    on_cancel = function()
      -- what another list shows is that one's
      if preview and preview.list == mine and before then
        local shown = preview.opts
        preview = nil
        -- options set since (a switch, a `setup()`) are the user's choice, there is no preview to take away
        if config.last_opts() ~= shown then
          return
        end
        require('color_my_ascii').setup(before.opts)
        applied, own_opts = before.applied, before.own_opts
        rehighlight()
      end
    end,
  })
  if not list then
    notify.error('The list of schemes did not open: ' .. tostring(reason))
  end
end

--- The name `pick_scheme` had while it was for Telescope only.
---@deprecated
M.telescope_picker = M.pick_scheme

return M
