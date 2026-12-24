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
  lines[#lines + 1] = '   or: :ColorMyAscii schemes pick (Telescope)'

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

--- Telescope picker for schemes
function M.telescope_picker()
  local has_telescope, _ = pcall(require, 'telescope')

  if not has_telescope then
    notify.error('Telescope not installed')
    return
  end

  local pickers = require('telescope.pickers')
  local finders = require('telescope.finders')
  local conf = require('telescope.config').values
  local actions = require('telescope.actions')

  -- Build entries
  local entries = {}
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

    entries[#entries + 1] = {
      value = name,
      display = string.format('%-10s  %s', name, table.concat(features, ' ')),
      ordinal = name,
      scheme = scheme,
    }
  end

  -- What cancelling goes back to: the options in force, and what the next switch builds on.
  local before, before_applied, before_own = require('color_my_ascii.config').last_opts(), applied, own_opts
  local previewed ---@type string|nil name of the scheme on screen, nil = still the one from before
  local chosen = false

  local picker

  --- Show the selected scheme. Skipped for the one already on screen (PERF-93): this is the plugin's most
  --- expensive operation end to end (full config merge, all lookup tables rebuilt, every managed buffer
  --- re-parsed), and Telescope sets the same selection again and again while it filters.
  ---@return string|nil name
  local function preview_scheme()
    -- The picker's own selection, nil until its list is there: get_selected_entry() is one global for all pickers
    -- and still names the entry of the last one until then.
    local selection = picker:get_selection()
    if not selection then
      return nil
    end
    if selection.value ~= previewed then
      previewed = selection.value
      apply_scheme(selection.scheme, selection.value)
      rehighlight()
    end
    return selection.value
  end

  picker = pickers.new({}, {
    prompt_title = 'Color Schemes',
    finder = finders.new_table({
      results = entries,
      entry_maker = function(entry)
        return entry
      end,
    }),
    sorter = conf.generic_sorter({}),
    attach_mappings = function(prompt_bufnr, _)
      -- Apply on select
      actions.select_default:replace(function()
        local name = preview_scheme()
        chosen = name ~= nil
        actions.close(prompt_bufnr)
        if name then
          notify.info(string.format('Applied scheme: %s', name))
        end
      end)

      return true
    end,
  })

  -- Telescope has no event for "the selection moved": its highlight moves while the cursor stays in the prompt, so
  -- no CursorMoved comes. Its own colorscheme picker wraps the same two functions for the preview and the way back.
  local set_selection = picker.set_selection
  function picker:set_selection(row)
    set_selection(self, row)
    preview_scheme()
  end

  local close_windows = picker.close_windows
  function picker.close_windows(status)
    close_windows(status)
    if previewed and not chosen then
      previewed = nil
      require('color_my_ascii').setup(before)
      applied, own_opts = before_applied, before_own
      rehighlight()
    end
  end

  picker:find()
end

return M
