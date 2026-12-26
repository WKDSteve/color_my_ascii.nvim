---@module 'color_my_ascii.debug'
--- Provides debugging utilities for inspecting configuration, groups, and character mappings.
--- Only loaded when debug mode is enabled in configuration.

local M = {}

---@type DebugConfig|nil
local debug_state = nil

---Check if debug module is enabled
---@internal
---@return boolean
local function is_enabled()
  local cfg = require('color_my_ascii.config').get()
  return cfg.debug_enabled == true
end

---Initialize debug module
---@param config DebugConfig
---@return nil
function M.setup(config)
  if not is_enabled() then
    return
  end

  debug_state = vim.tbl_deep_extend('force', {
    enabled = true,
  }, config or {})

  -- Rebuild the :ColorMyAscii verb so it now includes the inspect/stats
  -- debug routes (bindings.usrcmds.enable() checks debug_enabled itself and
  -- is safe to call again — see its docstring).
  require('color_my_ascii.bindings.usrcmds').enable()
end

---Get current debug state
---@return DebugConfig|nil
function M.get_state()
  return debug_state
end

return M
