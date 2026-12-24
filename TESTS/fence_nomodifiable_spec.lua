-- TESTS/fence_nomodifiable_spec.lua — the commands that change text, in a buffer that cannot be changed.
---@diagnostic disable: missing-fields, duplicate-set-field

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local config = require('color_my_ascii.config')
  config.setup({ fence_format = { formatters = { ascii = { 'cma-fmt' } } } })

  local DOC = { 'text', '```ascii', '┌─┐', '│ a │', '└─┘', '```', 'text' }
  local function doc()
    local buf = H.scratch('markdown', DOC)
    vim.bo[buf].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { 4, 0 })
    return buf
  end
  local file = vim.fn.tempname()
  vim.fn.writefile({ 'x' }, file)

  --- `fn` neither raises nor changes the buffer, and says why.
  local function refused(label, buf, fn)
    local msgs = H.capture_notify(function()
      local done, err = pcall(fn)
      ok(done, label .. ': does not raise: ' .. tostring(err))
    end)
    eq(table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|'), table.concat(DOC, '|'), label .. ': text kept')
    ok(H.notified(msgs, 'not modifiable'), label .. ': says why')
  end

  local system = vim.system
  local started = 0
  local finish
  vim.system = function(_, _, on_exit)
    started = started + 1
    finish = on_exit
  end

  for _, args in ipairs({ 'import ' .. file, 'lang lua', 'align', 'wrap', 'unwrap', 'format' }) do
    local buf = doc()
    vim.bo[buf].modifiable = false
    refused(args:match('^%a+'), buf, function()
      require('color_my_ascii.commands.fence').execute(args)
    end)
  end
  eq(started, 0, 'format: the formatter is not even started')

  local buf = doc()
  vim.bo[buf].modifiable = false
  -- its own notifier, bound to `vim.notify` when it is called
  refused('ensure-blank-lines', buf, function()
    require('color_my_ascii.commands.format').ensure_blank_lines()
  end)

  -- Locked while the formatter runs, or while the split is open.
  buf = doc()
  require('color_my_ascii.commands.fence.format').run({})
  vim.bo[buf].modifiable = false
  refused('format, locked later', buf, function()
    local seen = false
    finish({ code = 0, signal = 0, stdout = 'new\n', stderr = '' })
    vim.schedule(function()
      seen = true
    end)
    vim.wait(2000, function()
      return seen
    end, 10)
  end)
  vim.system = system

  buf = doc()
  local open = require('color_my_ascii.commands.fence.open')
  open.run({ '--split' })
  local tbuf = api.nvim_get_current_buf()
  vim.bo[buf].modifiable = false
  refused('open, locked later', buf, function()
    open.sync(tbuf)
  end)
  api.nvim_buf_delete(tbuf, { force = true })

  vim.fn.delete(file)
  config.setup({})
end
