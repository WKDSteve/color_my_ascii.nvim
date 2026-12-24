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

  --- Run a command that may be refused with an error, and return what was said.
  ---@param cmd string
  ---@return table
  local function refused(cmd)
    return H.capture_notify(function()
      pcall(vim.cmd, cmd)
    end)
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
    vim.cmd('silent write!') -- the undo changed the block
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
    local msgs = refused('write')
    eq(text(src), 'x|y', 'a removed block: its text is not put between other lines')
    ok(H.notified(msgs, 'no longer there'), 'a removed block is reported')
    done(src, tbuf)

    src, tbuf = session()
    api.nvim_buf_delete(src, { force = true })
    msgs = refused('write')
    ok(H.notified(msgs, 'closed'), 'a closed source buffer is reported')
    done(src, tbuf)
  end

  -- ---- the block was changed in the source: :w warns, :w! overwrites --------
  do
    local src, tbuf = session()
    api.nvim_buf_set_lines(src, 2, 3, false, { 'a', 'typed in the source' })
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'b' })
    local msgs = refused('write')
    eq(text(src), 'x|```lua|a|typed in the source|```|y', 'changed block: :w leaves it alone')
    ok(H.notified(msgs, 'was changed') and H.notified(msgs, ':w!'), 'changed block: says so, and what overwrites it')
    eq(text(tbuf), 'b', 'changed block: the edited text stays')
    eq(vim.bo[tbuf].modified, true, 'changed block: and is not saved')

    -- `silent!` (what some auto-save plugins use) drops the error that stops the write; as typed, because a pcall
    -- around it stops the write all the same
    H.capture_notify(function()
      api.nvim_feedkeys(vim.keycode(':silent! write<CR>'), 'tx', false)
    end)
    vim.wait(1000, function()
      return vim.bo[tbuf].modified
    end)
    eq(vim.bo[tbuf].modified, true, 'changed block: not saved with :silent! w, either')
    eq(text(src), 'x|```lua|a|typed in the source|```|y', 'changed block: nor written')

    refused('wq')
    ok(api.nvim_buf_is_valid(tbuf) and api.nvim_get_current_buf() == tbuf, 'changed block: :wq does not close')

    -- a copy may be written, and its bang does not count for the block
    local copy = vim.fn.tempname()
    refused('write! ' .. vim.fn.fnameescape(copy))
    eq(vim.fn.readfile(copy)[1], 'b', 'changed block: the text can go to another file')
    eq(text(src), 'x|```lua|a|typed in the source|```|y', 'and that leaves the block alone')
    vim.fn.delete(copy)

    refused('write!')
    eq(text(src), 'x|```lua|b|```|y', ':w! overwrites the block')
    eq(vim.bo[tbuf].modified, false, ':w! saves')

    -- compared with the last write, not with the text the split was opened on
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'c' })
    vim.cmd('silent write')
    eq(text(src), 'x|```lua|c|```|y', 'the next :w is an ordinary one')
    api.nvim_buf_set_lines(src, 2, 3, false, { 'a' })
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'd' })
    refused('write')
    eq(text(src), 'x|```lua|a|```|y', 'a change after a :w counts, too')

    done(src, tbuf)
  end

  -- ---- the temp directory is behind a link (macOS): still the split's own file --
  do
    local real = vim.fn.tempname()
    vim.fn.mkdir(real, 'p')
    if vim.uv.fs_symlink(real, real .. '_alias', { dir = true, junction = true }) then
      local tempname = vim.fn.tempname
      rawset(vim.fn, 'tempname', function()
        return real .. '_alias/block'
      end)
      local src, tbuf = session()
      rawset(vim.fn, 'tempname', tempname)
      -- The buffer under the name of the other side, whichever Neovim took.
      local get_name = api.nvim_buf_get_name
      for _, dir in ipairs({ real, real .. '_alias' }) do
        api.nvim_buf_get_name = function(b)
          return b == tbuf and dir .. '/block.lua' or get_name(b)
        end
        api.nvim_buf_set_lines(src, 2, 3, false, { 'typed in the source' })
        api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'b' })
        refused('write')
        eq(text(src), 'x|```lua|typed in the source|```|y', 'linked temp directory: :w leaves the block alone')
        eq(vim.bo[tbuf].modified, true, 'linked temp directory: and is not saved')
        refused('write!')
        eq(text(src), 'x|```lua|b|```|y', 'linked temp directory: :w! overwrites')
      end
      api.nvim_buf_get_name = get_name
      done(src, tbuf)
      vim.uv.fs_unlink(real .. '_alias')
    end
    vim.fn.delete(real, 'rf')
  end

  -- ---- the block only moved: no change --------------------------------------
  do
    local src, tbuf = session()
    api.nvim_buf_set_lines(src, 0, 0, false, { 'one', 'two' })
    api.nvim_buf_set_lines(src, -1, -1, false, { 'below' })
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'b' })
    vim.cmd('silent write')
    eq(text(src), 'one|two|x|```lua|b|```|y|below', 'moved block: written as before')
    eq(vim.bo[tbuf].modified, false, 'moved block: saved')
    done(src, tbuf)
  end

  -- ---- a block in a list item: its indent is no change ----------------------
  do
    local src = H.scratch('markdown', { '- i', '', '  ```lua', '  a', '  ```' })
    vim.bo[src].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { 4, 0 })
    open.run({ '--split' })
    local tbuf = api.nvim_get_current_buf()
    for _, line in ipairs({ 'b', 'c' }) do
      api.nvim_buf_set_lines(tbuf, 0, -1, false, { line, '' })
      vim.cmd('silent write')
      eq(text(src), '- i||  ```lua|  ' .. line .. '||  ```', 'list item: :w writes ' .. line)
    end
    done(src, tbuf)
  end

  -- ---- nothing that was not written back counts as saved --------------------
  do
    local src, tbuf = session()
    api.nvim_buf_set_lines(src, 1, 4, false, {})
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'b' })
    refused('write')
    eq(vim.bo[tbuf].modified, true, 'a removed block: the text is not saved')
    done(src, tbuf)
  end
end
