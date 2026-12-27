---@module 'color_my_ascii.commands.fence.lang'
--- `:Fence lang <language>` — change the language tag of the fence under the cursor.
local M = {}

local api = vim.api
local util = require('color_my_ascii.commands.fence.util')

--- `:Fence lang` entry point.
---@param argv string[] Tokens after `lang`; `argv[1]` is the new language tag.
function M.run(argv)
  local newlang = argv and argv[1]
  if not newlang or newlang == '' then
    util.notify('usage: :Fence lang <language>', vim.log.levels.WARN)
    return
  end
  local buf, block = util.current_block()
  if not block then
    util.notify('no fenced block under the cursor', vim.log.levels.WARN)
    return
  end
  if not util.modifiable(buf) then
    return
  end
  local open_line = api.nvim_buf_get_lines(buf, block.open_row, block.open_row + 1, false)[1] or ''
  -- Replace the language word only: the indent, a list marker or quote before the fence and the attributes behind
  -- the language (title="x", {1,3}) stay.
  local delim = open_line:match('^[^`~]*```+') or open_line:match('^[^`~]*~~~+')
  if not delim then
    util.notify('could not parse the opening fence line', vim.log.levels.WARN)
    return
  end
  local space, info = open_line:sub(#delim + 1):match('^(%s*)(.*)$')
  -- Attributes without a language before them ({1,3}, title="x") are no language word.
  local word = info:match('^[^%s{]*')
  if word:find('=', 1, true) then
    word = ''
  end
  local rest = info:sub(#word + 1)
  if word == '' and rest ~= '' then
    rest = ' ' .. rest
  end
  local line = delim .. space .. newlang .. rest
  api.nvim_buf_set_lines(buf, block.open_row, block.open_row + 1, false, { line })
  util.notify('fence language -> ' .. newlang)
end

return M
