---@module 'color_my_ascii.health'
--- Health check module for color_my_ascii.nvim
--- Provides diagnostic information via :checkhealth

local M = {}

local fn = vim.fn

--- Check if a module can be loaded
---@internal
---@param module_name string Name of the module to check
---@return boolean success True if module can be loaded
---@return string? error_msg Error message if loading failed
local function check_module(module_name)
  local ok, result = pcall(require, module_name)
  if not ok then
    return false, tostring(result)
  end
  return true, nil
end

--- Count files with a given extension directly inside a directory.
---
--- `vim.fn.readdir` takes `path` as an actual filesystem path, not a glob
--- pattern, so a metacharacter in the install path (`[`, `]`, `*`, `?`, `{}`,
--- a comma) can never be misread as pattern syntax the way `vim.fn.globpath`
--- would read it (XP-01) -- which would otherwise report 0 files found for a
--- directory that is not actually empty.
---@internal
---@param path string Path to directory
---@param ext string File extension without the dot (e.g. 'lua')
---@return integer count Number of files found
local function count_files(path, ext)
  local ok, entries = pcall(fn.readdir, path)
  if not ok or type(entries) ~= 'table' then
    return 0
  end
  local suffix = '.' .. ext
  local count = 0
  for _, name in ipairs(entries) do
    if name:sub(-#suffix) == suffix then
      count = count + 1
    end
  end
  return count
end

--- Main health check function
function M.check()
  local health = vim.health or require('health')

  health.start('color_my_ascii.nvim')

  -- Check core modules
  health.info('Checking core modules...')

  local core_modules = {
    'color_my_ascii',
    'color_my_ascii.config',
    'color_my_ascii.parser',
    'color_my_ascii.highlighter',
    'color_my_ascii.language_detector',
  }

  local all_core_ok = true
  for _, module in ipairs(core_modules) do
    local ok, err = check_module(module)
    if ok then
      health.ok(string.format('Module "%s" loaded successfully', module))
    else
      health.error(string.format('Module "%s" failed to load: %s', module, err))
      all_core_ok = false
    end
  end

  -- Check configuration
  health.info('Checking configuration...')

  local ok, config = pcall(require, 'color_my_ascii.config')
  if ok then
    local cfg = config.get()

    -- Check languages
    local lang_count = 0
    for _ in pairs(cfg.keywords) do
      lang_count = lang_count + 1
    end

    if lang_count > 0 then
      health.ok(string.format('%d language(s) loaded', lang_count))
    else
      health.warn('No languages loaded - keywords will not be highlighted')
    end

    -- Check groups
    local group_count = 0
    for _ in pairs(cfg.groups) do
      group_count = group_count + 1
    end

    if group_count > 0 then
      health.ok(string.format('%d character group(s) loaded', group_count))
    else
      health.warn('No character groups loaded - special characters will not be highlighted')
    end

    -- Check lookup tables
    local char_count = vim.tbl_count(config.char_lookup)
    local keyword_count = vim.tbl_count(config.keyword_lookup)

    if char_count > 0 then
      health.ok(string.format('%d character(s) in lookup table', char_count))
    else
      health.warn('Character lookup table is empty')
    end

    if keyword_count > 0 then
      health.ok(string.format('%d keyword(s) in lookup table', keyword_count))
    else
      health.info('Keyword lookup table is empty (keywords disabled or no languages loaded)')
    end

    -- Check feature flags
    health.info('Feature status:')
    health.info(string.format('  Keywords: %s', cfg.enable_keywords and 'enabled' or 'disabled'))
    health.info(string.format('  Language detection: %s', cfg.enable_language_detection and 'enabled' or 'disabled'))
    health.info(string.format('  Function names: %s', cfg.enable_function_names and 'enabled' or 'disabled'))
    health.info(
      string.format('  Bracket highlighting: %s', cfg.enable_bracket_highlighting and 'enabled' or 'disabled')
    )
    health.info(string.format('  Inline code: %s', cfg.enable_inline_code and 'enabled' or 'disabled'))
    health.info(string.format('  Empty fence as ASCII: %s', cfg.treat_empty_fence_as_ascii and 'enabled' or 'disabled'))
    health.info(string.format('  Default text highlight: %s', cfg.default_text_hl or 'none'))

    -- Unknown/mistyped setup() options never reach the merge (ERR-50), and a
    -- known option's out-of-range/wrong-typed value is degraded to its
    -- default rather than used as-is (ERR-22); report what the last call had
    -- to reject or degrade so a typo or bad value doesn't just look like a
    -- feature that silently does nothing.
    local cfg_issues = type(config.issues) == 'function' and config.issues() or {}
    if #cfg_issues == 0 then
      health.ok('Configuration options: all recognized and in range')
    else
      for _, issue in ipairs(cfg_issues) do
        health.warn(issue, { "Fix the option in require('color_my_ascii').setup({ ... })" })
      end
    end
  else
    health.error('Failed to load configuration module')
  end

  -- Check file structure
  health.info('Checking file structure...')

  local source = debug.getinfo(1, 'S').source:sub(2)
  local dir = fn.fnamemodify(source, ':h')

  -- Check languages directory
  local lang_path = dir .. '/languages'
  if fn.isdirectory(lang_path) == 1 then
    local lang_file_count = count_files(lang_path, 'lua')
    health.ok(string.format('Languages directory found with %d file(s)', lang_file_count))
  else
    health.error(string.format('Languages directory not found at: %s', lang_path), {
      'Reinstall color_my_ascii.nvim -- this directory ships with the plugin',
    })
  end

  -- Check groups directory
  local group_path = dir .. '/groups'
  if fn.isdirectory(group_path) == 1 then
    local group_file_count = count_files(group_path, 'lua')
    health.ok(string.format('Groups directory found with %d file(s)', group_file_count))
  else
    health.error(string.format('Groups directory not found at: %s', group_path), {
      'Reinstall color_my_ascii.nvim -- this directory ships with the plugin',
    })
  end

  -- Check for color schemes
  local schemes_path = dir .. '/schemes'
  if fn.isdirectory(schemes_path) == 1 then
    local scheme_file_count = count_files(schemes_path, 'lua')
    health.ok(string.format('Color schemes directory found with %d scheme(s)', scheme_file_count))
  else
    health.info('Color schemes directory not found (optional)')
  end

  -- Check plugin initialization
  health.info('Checking plugin initialization...')

  if vim.g.loaded_color_my_ascii == 1 then
    health.ok('Plugin initialized successfully')
  else
    health.info('Plugin not initialized - may not be loaded yet')
  end

  -- Check current buffer
  local bufnr = vim.api.nvim_get_current_buf()
  local filetype = vim.bo[bufnr].filetype

  health.info('Current buffer information:')
  health.info(string.format('  Filetype: %s', filetype))

  if filetype == 'markdown' then
    health.ok('Current buffer is markdown - plugin should be active')
  else
    health.info('Current buffer is not markdown - plugin will not activate')
  end

  -- Check for common issues
  health.info('Checking for common issues...')

  -- Treesitter integration (config.treesitter.{enabled,block_detection,syntax_highlight})
  local ts_cfg = ok and config.get().treesitter
  if ts_cfg and ts_cfg.enabled then
    if ts_cfg.block_detection then
      local parser_ts_ok, parser_ts = pcall(require, 'color_my_ascii.parser_ts')
      if parser_ts_ok and parser_ts.markdown_available() then
        health.ok('Treesitter block detection: markdown parser available')
      else
        health.info(
          'Treesitter block detection enabled, but no markdown parser found - falling back to the heuristic parser (:TSInstall markdown to enable)'
        )
      end
    end

    if ts_cfg.syntax_highlight then
      health.info(
        'Treesitter syntax highlighting enabled - availability is checked per block based on the detected language (:TSInstall <language> as needed); silently falls back to heuristic-only highlighting where unavailable'
      )
    end
  end

  -- Fenced-block syntax highlighting: report the fence languages in the current
  -- buffer and whether a treesitter parser is available for each. This is the
  -- usual reason a ```lang block isn't highlighted (missing parser / injection).
  do
    local fences_ok, fences = pcall(require, 'color_my_ascii.api.fences')
    if fences_ok and type(fences) == 'table' then
      local blist_ok, blocks = pcall(fences.list_blocks, bufnr, { lines = 'none' })
      if blist_ok and type(blocks) == 'table' and #blocks > 0 then
        local seen, missing, present = {}, {}, {}
        for _, b in ipairs(blocks) do
          local lang = type(b.lang) == 'string' and vim.trim(b.lang):lower() or ''
          if lang ~= '' and not seen[lang] then
            seen[lang] = true
            local has = pcall(vim.treesitter.language.add, lang)
            if has then
              present[#present + 1] = lang
            else
              missing[#missing + 1] = lang
            end
          end
        end
        if #present > 0 then
          health.ok('Fence languages with a treesitter parser: ' .. table.concat(present, ', '))
        end
        if #missing > 0 then
          health.info(
            'Fence languages WITHOUT a treesitter parser (no injected highlighting): '
              .. table.concat(missing, ', ')
              .. ' — install with :TSInstall <lang>'
          )
        end
      end
    end
  end

  -- lib.nvim is required: the :ColorMyAscii command is built on
  -- lib.nvim.bindings.usercmd.composer, the opt-in keymaps go through
  -- lib.nvim.bindings.keymap's registry, and notifications through
  -- lib.nvim.notify -- none of it has a fallback.
  local composer_ok, composer = pcall(require, 'lib.nvim.bindings.usercmd.composer')
  if composer_ok then
    health.ok('lib.nvim found - :ColorMyAscii command + keymap/notify integration available')
  else
    health.error('lib.nvim not found - :ColorMyAscii will fail to load', { 'Install "WKDSteve/lib.nvim"' })
  end

  -- The scheme picker (:ColorMyAscii schemes pick) is a list of lib.nvim.pick: whoever answers it, the scheme under the
  -- cursor shows only with `on_move`.
  local pick_ok, pick = pcall(require, 'lib.nvim.pick')
  if pick_ok and pick.available('on_move') then
    health.ok('the interactive scheme picker is available, with a live preview')
  elseif pick_ok then
    health.warn(
      'the interactive scheme picker has no live preview: this lib.nvim or pickers.nvim does not say where the cursor is',
      { 'Update "WKDSteve/lib.nvim" and, if installed, "WKDSteve/pickers.nvim"' }
    )
  end

  -- Public fence API (consumed by other plugins, e.g. markdown.nvim's fenced_scope)
  health.info('Checking public fence API...')
  local fences_ok, fences = pcall(require, 'color_my_ascii.api.fences')
  if
    fences_ok
    and type(fences) == 'table'
    and type(fences.list_blocks) == 'function'
    and type(fences.block_at) == 'function'
    and type(fences.is_markdown_lang) == 'function'
  then
    health.ok('Fence API available at require("color_my_ascii").fences (list_blocks/block_at/is_markdown_lang)')
  else
    health.error('Fence API failed to load - consumers like markdown.nvim will fall back to their own scanner')
  end

  -- Fence-line highlighting (optional full-line highlight of ``` delimiter lines)
  if ok then
    local flh = config.get().fence_line_highlight
    if flh and flh.enable then
      health.ok(
        string.format(
          'Fence-line highlight: enabled (preset "%s", apply_to "%s")',
          tostring(flh.preset or 'subtle'),
          tostring(flh.apply_to or 'all')
        )
      )
    else
      health.info('Fence-line highlight: disabled (set fence_line_highlight.enable = true to turn on)')
    end
  end

  -- Fence-content highlighting (optional full-width background of a block's interior)
  if ok then
    local fch = config.get().fence_content_highlight
    if fch and fch.enable then
      health.ok(
        string.format(
          'Fence-content highlight: enabled (preset "%s", shade "%s", amount %s, apply_to "%s")',
          tostring(fch.preset or '<follows fence_line_highlight>'),
          tostring(fch.shade or 'auto'),
          tostring(fch.amount or 6),
          tostring(fch.apply_to or 'all')
        )
      )
    else
      health.info('Fence-content highlight: disabled (set fence_content_highlight.enable = true to turn on)')
    end
  end

  -- Summary
  if all_core_ok then
    health.ok('All core modules loaded successfully')
  else
    health.error('Some core modules failed to load - plugin may not function correctly')
  end

  -- Only hand off to the composer if it actually loaded above -- otherwise
  -- this would re-require the exact module just reported as missing and
  -- raise, aborting the report right after the warning that was supposed to
  -- explain why (see health_menu_spec's "lib.nvim missing" case).
  if composer_ok then
    composer.checkhealth('ColorMyAscii')
  end
end

return M
