-- TESTS/fence_export_replace_spec.lua — :Fence export --replace: which lines go, and the link that stands there then.
---@diagnostic disable: missing-fields, duplicate-set-field

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  require('color_my_ascii.config').setup({})
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, 'p')

  local function text(buf)
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|')
  end
  local function doc(lines, row)
    local buf = H.scratch('markdown', lines)
    vim.bo[buf].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { row, 0 })
    return buf
  end
  local function run(args)
    require('color_my_ascii.commands.fence.export').run(args)
  end

  -- ---- the path prompt is answered after the buffer changed ----------------
  local kit = package.loaded['ui.kit']
  local submit
  package.loaded['ui.kit'] = {
    input = function(opts)
      submit = opts.on_submit
    end,
  }
  local buf = doc({ '```lua', 'a', '```', 'keep 1', 'keep 2' }, 2)
  run({ '--replace' })
  api.nvim_buf_set_lines(buf, 0, 0, false, { 'new 1', 'new 2', 'new 3' })
  local msgs = H.capture_notify(function()
    submit(dir .. '/late.lua')
  end)
  package.loaded['ui.kit'] = kit
  eq(text(buf), 'new 1|new 2|new 3|```lua|a|```|keep 1|keep 2', 'late path: other lines are not replaced by the link')
  ok(H.notified(msgs, 'not replaced'), 'late path: the user is told')
  eq(vim.fn.readfile(dir .. '/late.lua')[1], 'a', 'late path: the file is written')

  -- ---- a buffer that cannot be changed -------------------------------------
  buf = doc({ '```lua', 'a', '```' }, 2)
  vim.bo[buf].modifiable = false
  msgs = H.capture_notify(function()
    run({ dir .. '/locked.lua', '--replace' })
  end)
  eq(text(buf), '```lua|a|```', 'nomodifiable: the block stays')
  ok(H.notified(msgs, 'not modifiable'), 'nomodifiable: the user is told that it was not replaced')

  -- ---- the link --------------------------------------------------------------
  local function link(lines, row, file, fmt)
    require('color_my_ascii.config').setup({ fence_export = { replace_format = fmt } })
    buf = doc(lines, row)
    api.nvim_buf_set_name(buf, dir .. '/doc.md')
    msgs = H.capture_notify(function()
      run({ dir .. '/' .. file, '--replace' })
    end)
    local got = text(buf)
    api.nvim_buf_delete(buf, { force = true })
    return got
  end
  local BLOCK = { '```lua', 'a', '```' }
  eq(link(BLOCK, 2, 'plain.lua'), '[plain.lua](./plain.lua)', 'link: a plain path as it is')
  eq(link(BLOCK, 2, 'my file.lua'), '[my file.lua](<./my file.lua>)', 'link: a path with a blank stays one target')
  eq(link(BLOCK, 2, 'a (1.lua'), '[a (1.lua](<./a (1.lua>)', 'link: so does one with a parenthesis')
  eq(link(BLOCK, 2, 'x y.lua', '%s -> %s'), 'x y.lua -> ./x y.lua', 'link: another format gets the bare path')
  eq(link(BLOCK, 2, 'two.lua', '%s:\n%s'), 'two.lua:|./two.lua', 'link: a format with a line break')
  eq(link({ '- i', '', '  ```lua', '  a', '  ```' }, 4, 'l.lua'), '- i||  [l.lua](./l.lua)', 'link: stays in the item')

  -- the directory by another name (a link; the temp directory of macOS is behind one)
  local alias = dir .. '_alias'
  if vim.uv.fs_symlink(dir, alias, { dir = true, junction = true }) then
    require('color_my_ascii.config').setup({})
    vim.fn.mkdir(dir .. '/sub', 'p')
    for file, want in pairs({ ['alias.lua'] = './alias.lua', ['sub/alias.lua'] = './sub/alias.lua' }) do
      buf = doc(BLOCK, 2)
      api.nvim_buf_set_name(buf, vim.uv.fs_realpath(dir) .. '/doc.md')
      H.capture_notify(function()
        run({ alias .. '/' .. file, '--replace' })
      end)
      eq(text(buf), '[alias.lua](' .. want .. ')', 'link: relative through a linked directory')
      api.nvim_buf_delete(buf, { force = true })
    end
    vim.fn.delete(dir .. '/sub', 'rf')
    vim.uv.fs_unlink(alias)
  end

  eq(link(BLOCK, 2, 'bad.lua', '%d %s'), '```lua|a|```', 'link: a broken format leaves the block')
  ok(H.notified(msgs, 'replace_format'), 'link: and is reported')
  require('color_my_ascii.config').setup({})

  -- ---- overwriting: a write that fails half way leaves the old file --------
  local target = dir .. '/kept.lua'
  local function overwrite()
    local dialog = package.loaded['lib.nvim.ui.dialog']
    package.loaded['lib.nvim.ui.dialog'] = {
      yesno = function(_, _, cb)
        cb(true)
      end,
    }
    msgs = H.capture_notify(function()
      run({ target })
    end)
    package.loaded['lib.nvim.ui.dialog'] = dialog
  end
  local function bytes()
    local f = assert(io.open(target, 'rb'))
    local s = f:read('*a')
    f:close()
    return s
  end
  vim.fn.writefile({ 'the old text' }, target)
  buf = doc({ '```lua', 'new 1', 'new 2', '```' }, 2)

  local io_open, fs_write = io.open, vim.uv.fs_write
  rawset(io, 'open', function(path, mode)
    local f, err = io_open(path, mode)
    if not f or not mode or not mode:find('w', 1, true) then
      return f, err
    end
    return {
      write = function()
        return nil, 'ENOSPC'
      end,
      close = function()
        return f:close()
      end,
    }
  end)
  vim.uv.fs_write = function()
    return nil, 'ENOSPC'
  end
  overwrite()
  rawset(io, 'open', io_open)
  vim.uv.fs_write = fs_write
  eq(bytes(), 'the old text\n', 'full disk: the old file is still whole')
  ok(H.notified(msgs, 'failed to write'), 'full disk: reported')

  overwrite()
  eq(bytes(), 'new 1\nnew 2\n', 'overwrite: the new text, with one line end at the end')
  eq(#vim.fn.readdir(dir), #vim.fn.glob(dir .. '/*.lua', false, true), 'overwrite: no temp file is left')

  -- ---- overwriting a file that cannot be replaced, only written ------------
  vim.fn.writefile({ 'the old text' }, target)
  local mutate = require('lib.nvim.cross.fs.mutate')
  local rename_file = mutate.rename_file
  mutate.rename_file = function()
    return false, 'EPERM: operation not permitted'
  end
  overwrite()
  mutate.rename_file = rename_file
  eq(bytes(), 'new 1\nnew 2\n', 'held open by another program: written all the same')

  vim.fn.writefile({ 'the old text' }, target)
  if vim.uv.fs_link(target, dir .. '/second.lua') then
    overwrite()
    eq(vim.fn.readfile(dir .. '/second.lua')[1], 'new 1', 'a file with a second name: both show the new text')
  end

  vim.fn.delete(dir, 'rf')
end
