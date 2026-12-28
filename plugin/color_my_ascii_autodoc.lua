---@module 'color_my_ascii.autodoc'
--- Generates helptags for color_my_ascii.nvim if missing or stale.
--- This file is loaded exactly once at startup by Neovim.

-- Resolve plugin root directory from this file location
local source = debug.getinfo(1, 'S').source
if type(source) ~= 'string' then
  return
end

local file = source:sub(2)
local plugin_root = vim.fn.fnamemodify(file, ':h:h')
local doc_dir = plugin_root .. '/doc'
local tags_file = doc_dir .. '/tags'

--- Missing, or older than a help file: an edited doc/ in a local checkout (lazy.nvim
--- regenerates tags only for plugins it installs or updates itself).
---@return boolean
local function tags_stale()
  local tags = vim.uv.fs_stat(tags_file)
  if not tags then
    return true
  end
  -- Listed, not globbed: the directory is a name, not a pattern.
  local scan = vim.uv.fs_scandir(doc_dir)
  while scan do
    local name = vim.uv.fs_scandir_next(scan)
    if not name then
      break
    end
    local st = name:find('%.txt$') and vim.uv.fs_stat(doc_dir .. '/' .. name)
    if
      st and (st.mtime.sec > tags.mtime.sec or (st.mtime.sec == tags.mtime.sec and st.mtime.nsec > tags.mtime.nsec))
    then
      return true
    end
  end
  return false
end

-- Generate helptags only if necessary
if vim.fn.isdirectory(doc_dir) == 1 and tags_stale() then
  vim.schedule(function()
    -- `:helptags` reads its argument as a pattern, however it is escaped; `.` is none.
    local cwd = vim.uv.cwd()
    if not cwd or not vim.uv.chdir(doc_dir) then
      return
    end
    -- Neovim 0.13 makes the `.` absolute and expands `$NAME` in the result: a directory with the name of a set
    -- variable in its own name is not found. Those variables are away for the call.
    local env = {}
    for name in doc_dir:gmatch('%$([%w_]+)') do
      env[name] = env[name] or vim.env[name]
      vim.env[name] = nil
    end
    pcall(vim.api.nvim_cmd, { cmd = 'helptags', args = { '.' }, mods = { silent = true } }, {})
    for name, value in pairs(env) do
      vim.env[name] = value
    end
    vim.uv.chdir(cwd)
  end)
end
