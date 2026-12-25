-- TESTS/fence_run_late_spec.lua — :Fence run: the program ends after the user went on to another window or buffer, or
-- began to type.
--
-- The split opened there and took the focus. It belongs below the window of the
-- block, without the focus. No process is started: `vim.system` is replaced, and
-- the case decides when the program "ends".
---@diagnostic disable: missing-fields, duplicate-set-field

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local config = require('color_my_ascii.config')
  config.setup({ fence_run = { runners = { lua = 'cma-run' } } })

  --- Run a block, do `meanwhile`, then let the program end.
  ---@param meanwhile fun(asked: integer)
  ---@return table at
  local function late(meanwhile)
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    local src = H.scratch('markdown', { '```lua', 'x', '```' })
    vim.bo[src].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { 2, 0 })
    local asked = api.nvim_get_current_win()

    local system, finish, tmp = vim.system, nil, nil
    vim.system = function(cmd, _, on_exit)
      tmp, finish = cmd[#cmd], on_exit
      return {}
    end
    local started, err = pcall(H.capture_notify, function()
      require('color_my_ascii.commands.fence.run').run({})
    end)
    vim.system = system
    ok(started and finish, 'the program was started: ' .. tostring(err))

    meanwhile(asked)
    local at = { asked = asked, win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf() }
    local before = api.nvim_list_wins()
    at.msgs = H.capture_notify(function()
      finish({ code = 3, signal = 0, stdout = 'hello', stderr = '' })
      -- the temp file goes in the same tick in which the output is shown or not
      vim.wait(2000, function()
        return vim.fn.filereadable(tmp) == 0
      end, 10)
    end)
    eq(vim.fn.filereadable(tmp), 0, 'the answer was handled, and the temp file is gone')
    at.new = vim.tbl_filter(function(w)
      return not vim.tbl_contains(before, w)
    end, api.nvim_list_wins())
    at.now_win, at.now_buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    return at
  end

  local get_mode = api.nvim_get_mode
  local cases = {
    ['typing in the same window'] = {
      beside = true,
      go = function()
        api.nvim_get_mode = function()
          return { mode = 'i', blocking = false }
        end
      end,
    },
    ['another window'] = {
      beside = true,
      go = function()
        vim.cmd('new')
      end,
    },
    ['another window on the same buffer'] = {
      beside = true,
      go = function()
        vim.cmd('split')
      end,
    },
    ['another tab page'] = {
      beside = true,
      go = function()
        vim.cmd('tabnew')
      end,
    },
    ['another buffer in the same window'] = {
      go = function(asked)
        api.nvim_win_set_buf(asked, api.nvim_create_buf(true, false))
      end,
    },
    ['the window of the question is closed'] = {
      go = function(asked)
        vim.cmd('new')
        api.nvim_win_close(asked, true)
      end,
    },
  }
  for name, case in pairs(cases) do
    local answered, at = pcall(late, case.go)
    api.nvim_get_mode = get_mode
    ok(answered, name .. ': ' .. tostring(at))
    eq(#at.new, 1, name .. ': the output opens')
    local shown = at.new[1]
    eq(api.nvim_buf_get_lines(api.nvim_win_get_buf(shown), 0, 1, false)[1], 'hello', name .. ': with the text')
    if case.beside then
      eq(api.nvim_win_get_tabpage(shown), api.nvim_win_get_tabpage(at.asked), name .. ': in the tab page of the block')
      local below = api.nvim_win_call(at.asked, function()
        return vim.fn.win_getid(vim.fn.winnr('j'))
      end)
      eq(below, shown, name .. ': below the window of the block')
    end
    eq(at.now_win, at.win, name .. ': the focus stays')
    eq(at.now_buf, at.buf, name .. ': the buffer stays')
    eq(#at.msgs, 0, name .. ': no message')
  end

  -- Still there: the split opens as before.
  local at = late(function() end)
  eq(#at.new, 1, 'nothing changed: the split opens')
  eq(at.now_win, at.new[1], 'nothing changed: with the focus')
  eq(#at.msgs, 0, 'nothing changed: no message')
  eq(api.nvim_buf_get_lines(0, 0, 1, false)[1], 'hello', 'nothing changed: with the output')

  -- Two runs from one window: the split of the first takes the focus, which is not the user moving on.
  ---@param between fun(asked: integer) What happens after the first program ended
  ---@return integer opened Windows the second one opened
  ---@return table msgs
  local function twice(between)
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    local src = H.scratch('markdown', { '```lua', 'x', '```' })
    vim.bo[src].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { 2, 0 })
    local asked, system, runs = api.nvim_get_current_win(), vim.system, {}
    vim.system = function(cmd, _, on_exit)
      runs[#runs + 1] = { tmp = cmd[#cmd], finish = on_exit }
      return {}
    end
    local started, err = pcall(H.capture_notify, function()
      require('color_my_ascii.commands.fence.run').run({})
      require('color_my_ascii.commands.fence.run').run({})
    end)
    vim.system = system
    ok(started and #runs == 2, 'both programs were started: ' .. tostring(err))

    local function finish(n)
      runs[n].finish({ code = 0, signal = 0, stdout = 'run ' .. n, stderr = '' })
      vim.wait(2000, function()
        return vim.fn.filereadable(runs[n].tmp) == 0
      end, 10)
    end
    finish(1)
    eq(api.nvim_buf_get_lines(0, 0, 1, false)[1], 'run 1', 'two runs: the first output has the focus')
    between(asked)
    local wins = #api.nvim_list_wins()
    local msgs = H.capture_notify(function()
      finish(2)
    end)
    return #api.nvim_list_wins() - wins, msgs
  end

  local opened, msgs = twice(function() end)
  eq(opened, 1, 'two runs: the second output opens, too')
  eq(#msgs, 0, 'two runs: no message')
  eq(api.nvim_buf_get_lines(0, 0, 1, false)[1], 'run 2', 'two runs: it is the second one')

  opened, msgs = twice(function(asked)
    api.nvim_win_set_buf(asked, api.nvim_create_buf(true, false))
  end)
  eq(opened, 1, 'two runs, the window of the question shows another buffer: the second output opens')
  eq(#msgs, 0, 'two runs, another buffer: no message')
  eq(api.nvim_buf_get_lines(0, 0, 1, false)[1], 'run 1', 'two runs, another buffer: the focus stays')

  vim.cmd('silent! tabonly!')
  vim.cmd('silent! only!')
  config.setup({})
end
