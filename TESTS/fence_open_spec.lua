-- TESTS/fence_open_spec.lua — :Fence open: writing the split back into the block, over the life of a session.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  require('color_my_ascii.config').setup({})
  local open = require('color_my_ascii.commands.fence.open')

  local function text(buf)
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|')
  end

  --- A source buffer with one block, the split opened on it.
  ---@return integer src
  ---@return integer tbuf
  local function session()
    local src = H.scratch('markdown', { 'x', '```lua', 'a', '```', 'y' })
    vim.bo[src].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { 3, 0 })
    open.run({ '--split' })
    return src, api.nvim_get_current_buf()
  end

  local function done(src, tbuf)
    if api.nvim_buf_is_valid(tbuf) then
      api.nvim_buf_delete(tbuf, { force = true })
    end
    if api.nvim_buf_is_valid(src) then
      api.nvim_buf_delete(src, { force = true })
    end
  end

  -- ---- every :w replaces the block, not only the first ---------------------
  do
    local src, tbuf = session()
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { '1', '2' })
    vim.cmd('silent write')
    eq(text(src), 'x|```lua|1|2|```|y', 'first write: the block is replaced')
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { '1', '2', '3' })
    vim.cmd('silent write')
    eq(text(src), 'x|```lua|1|2|3|```|y', 'second write: replaced again, not appended')
    api.nvim_buf_set_lines(src, 0, 0, false, { 'new' })
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'z' })
    vim.cmd('silent write')
    eq(text(src), 'new|x|```lua|z|```|y', 'a write after a line was added above: still the same block')
    api.nvim_buf_call(src, function()
      vim.cmd('silent undo')
    end)
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'after undo' })
    vim.cmd('silent write')
    ok(text(src):find('```lua|after undo|```|y', 1, true) ~= nil, 'a write after an undo in the source: ' .. text(src))
    done(src, tbuf)
  end

  -- ---- :e! in the split takes the last written text and keeps the session --
  do
    local src, tbuf = session()
    local file = api.nvim_buf_get_name(tbuf)
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'dropped' })
    vim.cmd('silent edit!')
    eq(text(tbuf), 'a', ':e! brings the block text back')
    eq(vim.fn.filereadable(file), 1, ':e! does not delete the file')
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'b' })
    vim.cmd('silent write')
    eq(text(src), 'x|```lua|b|```|y', ':w after :e! still writes back')
    done(src, tbuf)
    eq(vim.fn.filereadable(file), 0, 'the file goes with the buffer')
  end

  -- ---- the block or its buffer is gone: say so, touch nothing --------------
  do
    local src, tbuf = session()
    api.nvim_buf_set_lines(src, 1, 4, false, {})
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'b' })
    local msgs = H.capture_notify(function()
      vim.cmd('silent write')
    end)
    eq(text(src), 'x|y', 'a removed block: its text is not put between other lines')
    ok(H.notified(msgs, 'no longer there'), 'a removed block is reported')
    done(src, tbuf)

    src, tbuf = session()
    api.nvim_buf_delete(src, { force = true })
    msgs = H.capture_notify(function()
      vim.cmd('silent write')
    end)
    ok(H.notified(msgs, 'closed'), 'a closed source buffer is reported')
    done(src, tbuf)
  end
end
