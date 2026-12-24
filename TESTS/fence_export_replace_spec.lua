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

  vim.fn.delete(dir, 'rf')
end
