-- TESTS/fence_yank_register_spec.lua — :Fence yank reports success only for a register that keeps the text.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  require('color_my_ascii.config').setup({})
  local yank = require('color_my_ascii.commands.fence.yank')

  local buf = H.scratch('markdown', { '```lua', 'a = 1', '```' })
  api.nvim_win_set_cursor(0, { 2, 0 })

  for _, arg in ipairs({ '--ansii', '_', '%', ':', 'ab' }) do
    vim.fn.setreg('-', 'kept')
    vim.fn.setreg('a', 'kept')
    local msgs = H.capture_notify(function()
      local done, err = pcall(yank.run, { arg })
      ok(done, arg .. ': does not raise: ' .. tostring(err))
    end)
    ok(not H.notified(msgs, 'yanked'), arg .. ': no success message')
    ok(H.notified(msgs, 'not a register'), arg .. ': says why')
    eq(vim.fn.getreg('-'), 'kept', arg .. ': register - untouched')
    eq(vim.fn.getreg('a'), 'kept', arg .. ': register a untouched')
  end

  H.capture_notify(function()
    yank.run({ 'z' })
  end)
  eq(vim.fn.getreg('z'), 'a = 1', 'a register is still filled')
  api.nvim_buf_delete(buf, { force = true })
end
