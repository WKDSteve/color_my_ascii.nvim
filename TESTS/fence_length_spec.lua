-- TESTS/fence_length_spec.lua — text that holds a fence itself needs longer fences around it.
---@diagnostic disable: missing-fields, duplicate-set-field

return function(H)
  local eq = H.eq
  local api = vim.api
  local config = require('color_my_ascii.config')
  config.setup({ fence_format = { formatters = { md = { 'cma-fmt' } } } })
  local fences = require('color_my_ascii.api.fences')

  local function text(buf)
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|')
  end
  local function doc(lines, row)
    local buf = H.scratch('markdown', lines)
    vim.bo[buf].bufhidden = 'hide'
    vim.bo[buf].undolevels = vim.bo[buf].undolevels -- closes the undo block of the setup
    api.nvim_win_set_cursor(0, { row, 0 })
    return buf
  end

  -- ---- wrap ----------------------------------------------------------------
  local buf = doc({ '```lua', 'a', '```', 'after' }, 1)
  require('color_my_ascii.commands.fence.wrap').wrap({ 'md' }, { range = 2, line1 = 1, line2 = 3 })
  eq(text(buf), '````md|```lua|a|```|````|after', 'wrap: the new fences are longer than the wrapped ones')
  eq(fences.list_blocks(buf)[1].close_row, 4, 'wrap: one block around all of it')

  -- ---- import --------------------------------------------------------------
  local file = vim.fn.tempname() .. '.md'
  vim.fn.writefile({ 't', '````', 'x', '````' }, file)
  local MD = { '```md', 'a', '```', 'after' }
  buf = doc(MD, 2)
  require('color_my_ascii.commands.fence.import').run({ file })
  eq(text(buf), '`````md|t|````|x|````|`````|after', 'import: the fences grow with the imported text')
  eq(#fences.list_blocks(buf), 1, 'import: still one block')
  vim.cmd('silent undo')
  eq(text(buf), table.concat(MD, '|'), 'import: one undo step')
  vim.fn.delete(file)

  buf = doc({ '~~~md', 'a', '~~~' }, 2)
  local tilde = vim.fn.tempname() .. '.md'
  vim.fn.writefile({ '```', 'x', '```' }, tilde)
  require('color_my_ascii.commands.fence.import').run({ tilde })
  eq(text(buf), '~~~md|```|x|```|~~~', 'import: a fence of the other character closes nothing')
  vim.fn.delete(tilde)

  -- ---- open: twice, the anchors stay on the block --------------------------
  buf = doc(MD, 2)
  local open = require('color_my_ascii.commands.fence.open')
  open.run({ '--split' })
  local tbuf = api.nvim_get_current_buf()
  api.nvim_buf_set_lines(tbuf, 0, -1, false, { '```', 'x', '```' })
  open.sync(tbuf)
  eq(text(buf), '````md|```|x|```|````|after', 'open: :w makes the fences longer')
  api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'y' })
  open.sync(tbuf)
  eq(text(buf), '````md|y|````|after', 'open: the next :w still replaces the block')
  api.nvim_buf_delete(tbuf, { force = true })

  -- ---- format --------------------------------------------------------------
  buf = doc(MD, 2)
  local system, finish = vim.system, nil
  vim.system = function(_, _, on_exit)
    finish = on_exit
  end
  require('color_my_ascii.commands.fence.format').run({})
  vim.system = system
  finish({ code = 0, signal = 0, stdout = '```\nx\n```\n', stderr = '' })
  vim.wait(2000, function()
    return text(buf) ~= table.concat(MD, '|')
  end, 10)
  eq(text(buf), '````md|```|x|```|````|after', 'format: the fences grow with the output')

  config.setup({})
end
