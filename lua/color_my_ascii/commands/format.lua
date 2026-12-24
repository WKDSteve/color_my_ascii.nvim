---@module 'color_my_ascii.commands.format'
--- Formatting commands for markdown code blocks

local M = {}

local api = vim.api
local notify = require('lib.nvim.notify').create('[color_my_ascii]')

--- Ensure blank lines before and after all fenced code blocks
function M.ensure_blank_lines()
  local bufnr = api.nvim_get_current_buf()
  local lines = api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local line_count = #lines

  if not vim.bo[bufnr].modifiable then
    notify.warn("The buffer is not modifiable ('nomodifiable')")
    return
  end

  if line_count == 0 then
    notify.warn('Empty buffer')
    return
  end

  -- The rows a blank line goes in front of: a block's opening fence and the row
  -- below its closing one, a set, since both can be the same row. The blocks come
  -- from the parser, which knows what a line-by-line look at the backticks does
  -- not: `` ```code``` `` in a paragraph opens nothing, and in "- ```sh" a block
  -- starts behind the list marker. Take either wrong and every later fence is
  -- read the wrong way round, with the blank lines INSIDE the blocks.
  ---@type table<integer, boolean>
  local before = {}
  for _, block in ipairs(require('color_my_ascii.api.fences').list_blocks(bufnr)) do
    local open_row, close_row = block.open_row, block.close_row
    -- A fence behind a list marker or in a quote: an empty line would split the item or the quote.
    if open_row > 0 and lines[open_row] ~= '' and lines[open_row + 1]:find('^%s*[`~]') then
      before[open_row] = true
    end
    if close_row + 1 < line_count and lines[close_row + 2] ~= '' and lines[close_row + 1]:find('^%s*[`~]') then
      before[close_row + 1] = true
    end
  end

  local rows = vim.tbl_keys(before)
  table.sort(rows, function(x, y)
    return x > y
  end)
  -- Bottom up, one line each: the rows above stay valid, and so do marks and folds.
  for _, row in ipairs(rows) do
    api.nvim_buf_set_lines(bufnr, row, row, false, { '' })
  end
  local changes = #rows

  if changes > 0 then
    notify.info(string.format('Added %d blank line(s)', changes))
  else
    notify.info('No changes needed')
  end
end

return M
