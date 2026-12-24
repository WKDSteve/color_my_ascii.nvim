---@module 'color_my_ascii.commands.fence.path'
--- File paths as arguments of `:Fence export` / `:Fence import`: their completion, and the way back from what
--- stands on the command line to the file.
---
--- A completed name is written so that the command reads that very name again: a blank as `\ ` (outside of
--- quotes; read back by the tokenizer), `$NAME` / `%NAME%` in a file name as `\$NAME` / `\%NAME%` if it would be
--- replaced otherwise, and `./` before a name that starts like something else (`~`, a quote, `--`). `#` and a
--- single `%` need nothing: Neovim does not expand the arguments of `:Fence`.
---
--- On Windows the backslash is the separator: `C:\Users\%USERNAME%` goes through the variable there. A file name
--- with a reference in it cannot be written then, and is not offered; one with a blank is offered in quotes.
local M = {}

local expand_path = require('lib.nvim.cross.fs.expand_path')

--- Whether the backslash separates directories here (a function of its own, so a spec can ask for either system).
---@return boolean
function M.is_windows()
  return require('lib.nvim.cross.platform.is_windows')()
end

--- The references `expand_path` replaces.
local REFS = { '%%[%w_]+%%', '%$[%w_]+', '%${[%w_]+}' }

--- Whether `ref` stands for something. One that does not is an ordinary part of the name, and a backslash before
--- it is an ordinary backslash (`C:\$Recycle.Bin`).
---@internal
---@param ref string
---@return boolean
local function is_set(ref)
  return expand_path(ref) ~= ref
end

--- `~` and environment variables of a path argument, replaced; a masked reference (`\$NAME`) stays as `$NAME`,
--- except on Windows.
--- Not vim.fn.expand(), which also runs backtick spans through 'shell' and resolves %/#/<cfile> on this raw,
--- user-typed text.
---@param arg string
---@return string
function M.expand(arg)
  if M.is_windows() then
    return expand_path(arg)
  end
  local kept = {}
  for _, ref in ipairs(REFS) do
    arg = arg:gsub('\\(' .. ref .. ')', function(r)
      if not is_set(r) then
        return nil
      end
      kept[#kept + 1] = r
      return '\1' .. #kept .. '\1'
    end)
  end
  return (expand_path(arg):gsub('\1(%d+)\1', function(i)
    return kept[tonumber(i)]
  end))
end

--- `name`, written so that `M.expand` leaves its references alone; nil if there is no way to write it.
---@internal
---@param name string
---@return string|nil
local function mask_refs(name)
  local found = false
  for _, ref in ipairs(REFS) do
    name = name:gsub(ref, function(r)
      if not is_set(r) then
        return nil
      end
      found = true
      return '\\' .. r
    end)
  end
  if found and M.is_windows() then
    return nil
  end
  return name
end

--- Names in the directory of `lead` that go on like its last part, compared as plain text. For names Neovim's own
--- completion takes for a variable, a home directory or a pattern.
---@internal
---@param lead string
---@return string[]
local function list_plain(lead)
  local head, tail = lead:match('^(.*[/\\])([^/\\]*)$')
  local windows = M.is_windows()
  if not head or (not windows and lead:match('\\[$%%][^/\\]*$')) then
    -- The last backslash masks a reference, it is no separator.
    head, tail = lead:match('^(.*/)([^/]*)$')
    head, tail = head or '', tail or lead
  end
  if not windows then
    tail = tail:gsub('\\([$%%])', '%1')
  end
  local dir = head == '' and '.' or M.expand(head)
  local out = {}
  -- Not `vim.fs.dir`: it fills in environment variables, also in the name of a directory.
  local scan = vim.uv.fs_scandir(dir)
  local function next_entry()
    if scan then
      return vim.uv.fs_scandir_next(scan)
    end
  end
  for name, kind in next_entry do
    local masked = mask_refs(name)
    if masked and name:sub(1, #tail) == tail and (name:sub(1, 1) ~= '.' or tail ~= '') then
      if kind == 'link' then
        kind = (vim.uv.fs_stat(dir .. '/' .. name) or {}).type
      end
      out[#out + 1] = head .. masked .. (kind == 'directory' and '/' or '')
    end
  end
  table.sort(out)
  return out
end

--- Paths that go on from `lead`, each as `M.expand` reads it.
---@internal
---@param lead string
---@return string[]
local function candidates(lead)
  local out = {}
  for _, found in ipairs(vim.fn.getcompletion(lead, 'file')) do
    local name = mask_refs(found)
    -- Windows finds the directory `x` as `x.`, too: that is no name that goes on from `$NAME.`
    if vim.fn.has('win32') == 1 and found:find('[^./\\]%.[/\\]$') then
      name = nil
    end
    -- `~/…` was typed as the home directory, any other `~` in front is part of a name.
    if name and name:sub(1, 1) == '~' and lead:sub(1, 1) ~= '~' then
      name = './' .. name
    end
    out[#out + 1] = name
  end
  if #out == 0 and lead:find('[$~%%`%[*?{]') then
    for _, name in ipairs(list_plain(lead)) do
      out[#out + 1] = (name:sub(1, 1) == '~' and not lead:find('^~[^/\\]*[/\\]')) and './' .. name or name
    end
  end
  return out
end

--- Complete the path argument at the cursor.
---@param arglead string What Neovim takes for the argument, and replaces
---@param open? { quote: string, text: string } The open quote the cursor is in, and the text behind it. Neovim does
---  not know these quotes: `arglead` is only the part behind the last blank.
---@return string[]
function M.complete(arglead, open)
  local out = {}
  if not open then
    local windows = M.is_windows()
    for _, path in ipairs(candidates(windows and arglead or arglead:gsub('\\(%s)', '%1'))) do
      if path:match('^["\']') or path:sub(1, 2) == '--' then
        path = './' .. path
      end
      if not windows then
        out[#out + 1] = (path:gsub('%s', '\\%0'))
      elseif not path:find('%s') then
        out[#out + 1] = path
      elseif not path:find('"', 1, true) then
        out[#out + 1] = '"' .. path .. (path:match('[/\\]$') and '' or '"')
      end
    end
    return out
  end

  local typed = open.quote .. open.text
  local before = typed:sub(1, #typed - #arglead) -- stays on the command line
  for _, path in ipairs(candidates(open.text)) do
    if path:sub(1, 2) == '--' then
      path = './' .. path
    end
    local full = open.quote .. path
    if full:sub(1, #before) ~= before then
      -- `$NAME/my d`: Neovim gives the directory back expanded; keep it as typed.
      full = open.quote .. (open.text:match('^.*[/\\]') or '') .. path:match('[^/\\]*[/\\]?$')
    end
    -- A name with that quote in it cannot be written in it.
    if full:sub(1, #before) == before and not path:find(open.quote, 1, true) then
      out[#out + 1] = full:sub(#before + 1) .. (path:match('[/\\]$') and '' or open.quote)
    end
  end
  return out
end

return M
