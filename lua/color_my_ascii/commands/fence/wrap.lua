---@module 'color_my_ascii.commands.fence.wrap'
--- `:Fence wrap [lang]`   — wrap the current line or visual range in a fence.
--- `:Fence unwrap`        — remove the fence around the block under the cursor.
local M = {}

local api = vim.api
local util = require('color_my_ascii.commands.fence.util')

--- Wrap the current line (or `:'<,'>` range) in a fenced block.
---@param argv string[]
---@param ctx? table Command opts ({ range, line1, line2 })
function M.wrap(argv, ctx)
  local lang = (argv and argv[1]) or ''
  local buf = api.nvim_get_current_buf()
  if not util.modifiable(buf) then
    return
  end

  local l1, l2
  if ctx and type(ctx.range) == 'number' and ctx.range > 0 then
    l1, l2 = ctx.line1, ctx.line2
  else
    l1 = api.nvim_win_get_cursor(0)[1]
    l2 = l1
  end
  if l1 > l2 then
    l1, l2 = l2, l1
  end

  -- Longer than any fence in the wrapped lines, which would close the block.
  local inside = util.longest_fence(api.nvim_buf_get_lines(buf, l1 - 1, l2, false), '`')
  local delim = ('`'):rep(math.max(3, inside + 1))

  -- Insert the closing fence first (higher line index) so l1 stays valid.
  api.nvim_buf_set_lines(buf, l2, l2, false, { delim })
  api.nvim_buf_set_lines(buf, l1 - 1, l1 - 1, false, { delim .. lang })
  util.notify(('wrapped lines %d-%d in a fence'):format(l1, l2))
end

--- Remove the fence delimiters around the block under the cursor.
---@param _argv string[]
function M.unwrap(_argv)
  local buf, block = util.current_block()
  if not block then
    util.notify('no fenced block under the cursor', vim.log.levels.WARN)
    return
  end
  if not util.modifiable(buf) then
    return
  end
  -- A fence behind a list marker shares its line with it: the marker moves to the first line of the code.
  local open_line = api.nvim_buf_get_lines(buf, block.open_row, block.open_row + 1, false)[1] or ''
  local lead = open_line:match('^(.-)```') or open_line:match('^(.-)~~~') or ''
  local head = {}
  if lead:find('[^%s>]') then
    local first = util.code(buf, block)[1]
    head[1] = first and lead .. first or (lead:gsub('%s+$', ''))
  end
  -- Delete the closing fence first so open_row stays valid.
  api.nvim_buf_set_lines(buf, block.close_row, block.close_row + 1, false, {})
  local taken = (#head > 0 and block.content_end > block.content_start) and 2 or 1
  api.nvim_buf_set_lines(buf, block.open_row, block.open_row + taken, false, head)
  util.notify('unwrapped fence')
end

return M
