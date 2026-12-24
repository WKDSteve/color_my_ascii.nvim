-- TESTS/highlight_order_spec.lua — reading highlights back gives what is on screen where marks overlap.
---@diagnostic disable: missing-fields

return function(H)
  local eq = H.eq
  local api = vim.api
  if not (pcall(vim.treesitter.language.add, 'lua') and vim.treesitter.query.get('lua', 'highlights')) then
    print('n/a  no lua treesitter parser with a highlights query')
    return
  end
  local cma = require('color_my_ascii')
  cma.setup({})

  local LINE = 'local s = "if x" -- if y'
  local buf = H.scratch('markdown', { '```lua', LINE, '```' })
  vim.bo[buf].bufhidden = 'hide'
  cma.setup_buffer(buf)
  local block = cma.fences.list_blocks(buf)[1]

  local function group_at(text)
    local at = LINE:find(text, 1, true) - 1
    local col = 0
    for _, run in ipairs(cma.highlight.runs_for_block(buf, block)[1]) do
      col = col + #run.text
      if at < col then
        return run.group
      end
    end
  end
  eq(group_at('if x'), '@string', 'a keyword inside a string has the color of the string')
  eq(group_at('-- if'), '@comment', 'a comment has the color of the comment, not of @spell')
  eq(group_at('if y'), '@comment', 'and so has a keyword in it')

  -- Three captures on one word: @variable, @function.call, @function.builtin.
  local call_buf = H.scratch('markdown', { '```lua', 'print(1)', '```' })
  vim.bo[call_buf].bufhidden = 'hide'
  cma.setup_buffer(call_buf)
  local captures = {}
  local text_parser = vim.treesitter.get_string_parser('print(1)', 'lua')
  local query = assert(vim.treesitter.query.get('lua', 'highlights'))
  for id, node in query:iter_captures(text_parser:parse()[1]:root(), 'print(1)', 0, -1) do
    local _, from, _, to = node:range()
    if from == 0 and to == 5 then
      captures[#captures + 1] = '@' .. query.captures[id]
    end
  end
  if #captures > 2 then
    local runs = cma.highlight.runs_for_block(call_buf, cma.fences.list_blocks(call_buf)[1])[1]
    eq(runs[1].group, captures[#captures], 'the last of several captures on one word is on top')
  else
    print('n/a  the lua query of this Neovim has fewer than three captures on a builtin')
  end
  api.nvim_buf_delete(call_buf, { force = true })
  api.nvim_set_current_buf(buf)

  api.nvim_win_set_cursor(0, { 2, LINE:find('if x', 1, true) - 1 })
  local info = table.concat(require('color_my_ascii.commands.hover').info_at_cursor(buf) or {}, '\n')
  eq(info:match('Applied highlight: (%S+)'), '@string', 'hover names the group on top')
  api.nvim_win_set_cursor(0, { 2, LINE:find('y', 1, true) - 1 })
  info = table.concat(require('color_my_ascii.commands.hover').info_at_cursor(buf) or {}, '\n')
  eq(info:match('Applied highlight: (%S+)'), '@comment', 'hover does not name @spell')

  api.nvim_buf_delete(buf, { force = true })
end
