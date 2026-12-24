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

--- Paths that go on from `lead`, each as `M.expand` reads it. The directory part stays as typed, the name behind it
--- is masked. A lib.nvim without `complete_path` offers nothing.
---@internal
---@param lead string
---@return string[]
local function candidates(lead)
  local found, complete_path = pcall(require, 'lib.nvim.fs.complete_path')
  if not found then
    return {}
  end
  local windows = M.is_windows()
  local head = lead:match(windows and '^.*[/\\]' or '^.*/') or ''
  local out = {}
  for _, path in ipairs(complete_path(lead, 'file')) do
    -- Without a directory part `path` is a name, or the directory `~` or a variable stands for.
    local name = mask_refs(head == '' and path or path:match(windows and '[^/\\]*[/\\]?$' or '[^/]*/?$'))
    if name and head == '' and name:sub(1, 1) == '~' then
      name = './' .. name
    end
    out[#out + 1] = name and head .. name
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
      -- `~my d`: the `./` put in front does not fit what stays on the command line.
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
