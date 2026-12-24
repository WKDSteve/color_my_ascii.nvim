-- TESTS/fence_actions_spec.lua — :Fence yank/lang/import/wrap/unwrap/select/open.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  require('color_my_ascii.config').setup({})

  local function md_buf()
    return H.scratch('markdown', {
      '# Doc', -- 1
      '', -- 2
      '```javascript', -- 3
      'let a = 0;', -- 4
      'log(a);', -- 5
      '```', -- 6
      'after', -- 7
    })
  end

  -- ---- yank ----------------------------------------------------------------
  do
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    require('color_my_ascii.commands.fence.yank').run({ 'z' })
    eq(vim.fn.getreg('z'), 'let a = 0;\nlog(a);', 'yank: register content (no markers)')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- yank --ansi -----------------------------------------------------------
  do
    local buf = md_buf()
    local cma = require('color_my_ascii')
    cma.setup({})
    cma.setup_buffer(buf)
    api.nvim_win_set_cursor(0, { 4, 0 })
    require('color_my_ascii.commands.fence.yank').run({ 'z', '--ansi' })
    local ESC = string.char(27)
    local reg_text = vim.fn.getreg('z')
    ok(reg_text:find(ESC, 1, true) ~= nil, 'yank --ansi: register holds ANSI escape codes')
    local stripped = reg_text:gsub(ESC .. '%[[%d;]*m', '')
    eq(stripped, 'let a = 0;\nlog(a);', 'yank --ansi: stripped of escapes matches plain content')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- lang ----------------------------------------------------------------
  do
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    require('color_my_ascii.commands.fence.lang').run({ 'typescript' })
    eq(api.nvim_buf_get_lines(buf, 2, 3, false)[1], '```typescript', 'lang: retagged opening fence')
    eq(api.nvim_buf_get_lines(buf, 5, 6, false)[1], '```', 'lang: closing fence untouched')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- import --------------------------------------------------------------
  do
    local buf = md_buf()
    local tmp = vim.fn.tempname() .. '.js'
    vim.fn.writefile({ 'const x = 42;', 'export default x;' }, tmp)
    api.nvim_win_set_cursor(0, { 4, 0 })
    require('color_my_ascii.commands.fence.import').run({ tmp })
    local L = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(L[4], 'const x = 42;', 'import: interior replaced (line 1)')
    eq(L[5], 'export default x;', 'import: interior replaced (line 2)')
    eq(L[3], '```javascript', 'import: opening fence kept')
    ok(vim.tbl_contains(L, '```'), 'import: closing fence kept')
    vim.fn.delete(tmp)
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- import: path is expanded, never run as a shell/Vim-special ----------
  --
  -- `vim.fn.expand()` treats a backtick span as command substitution through
  -- 'shell' and `%`/`#`/`<cfile>` as Vim specials; the import path is raw
  -- user/argv text, so only `~`/env-var expansion is appropriate (SEC-34).
  do
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    local msgs = H.capture_notify(function()
      require('color_my_ascii.commands.fence.import').run({ '`echo pwned`' })
    end)
    local reported = false
    for _, m in ipairs(msgs) do
      if tostring(m.msg):find('`echo pwned`', 1, true) then
        reported = true
      end
    end
    ok(reported, 'import: the backtick span is reported literally, not run through the shell')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- wrap (current line) + unwrap ---------------------------------------
  do
    local buf = H.scratch('markdown', { 'plain one', 'plain two' })
    api.nvim_win_set_cursor(0, { 1, 0 })
    require('color_my_ascii.commands.fence.wrap').wrap({ 'lua' }, nil)
    local L = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(L[1], '```lua', 'wrap: opening fence with lang')
    eq(L[2], 'plain one', 'wrap: content between fences')
    eq(L[3], '```', 'wrap: closing fence')
    -- now unwrap it
    api.nvim_win_set_cursor(0, { 2, 0 })
    require('color_my_ascii.commands.fence.wrap').unwrap({})
    local U = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(U[1], 'plain one', 'unwrap: content preserved')
    ok(not vim.tbl_contains(U, '```lua'), 'unwrap: fence removed')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- wrap (visual range via ctx) ----------------------------------------
  do
    local buf = H.scratch('markdown', { 'a', 'b', 'c' })
    require('color_my_ascii.commands.fence.wrap').wrap({ '' }, { range = 2, line1 = 1, line2 = 3 })
    local L = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(L[1], '```', 'wrap range: open before line1')
    eq(L[5], '```', 'wrap range: close after line3')
    eq(L[2], 'a', 'wrap range: content start')
    eq(L[4], 'c', 'wrap range: content end')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- select --------------------------------------------------------------
  do
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    require('color_my_ascii.commands.fence.select').run({})
    eq(api.nvim_win_get_cursor(0)[1], 5, 'select: cursor at last interior line')
    ok(vim.fn.mode():match('[vV]') ~= nil, 'select: in visual mode')
    vim.cmd('normal! \27') -- leave visual mode
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- open (edit-in-split + sync back) -----------------------------------
  do
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    local open = require('color_my_ascii.commands.fence.open')
    open.run({ '--split' })
    local tbuf = api.nvim_get_current_buf()
    ok(tbuf ~= buf, 'open: opened a new buffer')
    -- edit the temp buffer and sync back
    api.nvim_buf_set_lines(tbuf, 0, -1, false, { 'let a = 99;', 'log(a);', "log('extra');" })
    open.sync(tbuf)
    local L = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(L[4], 'let a = 99;', 'open/sync: edit reflected in source')
    ok(vim.tbl_contains(L, "log('extra');"), 'open/sync: added line synced')
    eq(L[3], '```javascript', 'open/sync: fence preserved')
    open.cleanup(tbuf)
    pcall(api.nvim_buf_delete, tbuf, { force = true })
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- open: a finished session takes back its autocmd records and group ---
  -- The group is named after the temp buffer, which nothing ever asks for twice,
  -- so deleting the group alone (or nothing) left two records in lib.nvim's
  -- registry per `:Fence open` for the rest of the session.
  do
    local lib_autocmd = require('lib.nvim.bindings.autocmd')
    local open = require('color_my_ascii.commands.fence.open')
    local function records_for(b)
      return #lib_autocmd.registered({ group = 'ColorMyAsciiFenceOpen_' .. b })
    end

    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    open.run({ '--split' })
    local tbuf = api.nvim_get_current_buf()
    ok(records_for(tbuf) > 0, 'open: a session records its autocmds')
    open.cleanup(tbuf)
    eq(records_for(tbuf), 0, 'open: cleanup takes the records back')
    ok(not pcall(api.nvim_get_autocmds, { group = 'ColorMyAsciiFenceOpen_' .. tbuf }), 'open: ...and the augroup')
    pcall(api.nvim_buf_delete, tbuf, { force = true })

    -- Closing the temp buffer is the usual way out: its own hook runs cleanup.
    local before = #lib_autocmd.registered()
    for _ = 1, 5 do
      api.nvim_win_set_cursor(0, { 4, 0 })
      open.run({ '--split' })
      local b = api.nvim_get_current_buf()
      api.nvim_buf_delete(b, { force = true })
      eq(records_for(b), 0, 'open: wiping the temp buffer takes the records back')
    end
    eq(#lib_autocmd.registered(), before, 'open: repeated sessions do not grow the registry')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- align (:Fence align wiring; algorithm itself in box_align_spec) -----
  do
    local buf = H.scratch('markdown', {
      '```ascii',
      '┌────┐',
      '│ hi │',
      '│ world  │',
      '└────┘',
      '```',
    })
    api.nvim_win_set_cursor(0, { 3, 0 })
    require('color_my_ascii.commands.fence.align').run({})
    local L = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(L[2], '┌────────┐', 'align: fence content rewritten in the buffer')
    eq(L[3], '│ hi     │', 'align: interior row padded to match')
    eq(L[6], '```', 'align: closing fence untouched')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- align: no boxes -> no-op, no error -----------------------------------
  do
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    local L_before = api.nvim_buf_get_lines(buf, 0, -1, false)
    local okrun = pcall(require('color_my_ascii.commands.fence.align').run, {})
    ok(okrun, 'align: does not error on a block with no boxes')
    local L_after = api.nvim_buf_get_lines(buf, 0, -1, false)
    eq(table.concat(L_after, '\n'), table.concat(L_before, '\n'), 'align: buffer untouched when nothing to align')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- run / format: a program ended by a signal is a failure ---------------
  --
  -- libuv reports it as exit code 0 plus the signal, with the output so far.
  do
    require('color_my_ascii.config').setup({
      fence_format = { formatters = { javascript = { 'cma-killed' } } },
      fence_run = { runners = { javascript = 'cma-killed' } },
    })
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    local before = api.nvim_buf_get_lines(buf, 0, -1, false)
    local system = vim.system
    vim.system = function(_, _, on_exit) ---@diagnostic disable-line: duplicate-set-field
      on_exit({ code = 0, signal = 9, stdout = 'half\n', stderr = '' })
    end
    local msgs = H.capture_notify(function()
      require('color_my_ascii.commands.fence.format').run({})
      vim.wait(50)
    end)
    eq(
      table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|'),
      table.concat(before, '|'),
      'format: the output of a killed formatter does not replace the block'
    )
    ok(vim.inspect(msgs):find('formatter failed: exit 137', 1, true) ~= nil, 'format: a killed formatter is reported')

    local wins = #api.nvim_list_wins()
    require('color_my_ascii.commands.fence.run').run({})
    vim.wait(1000, function()
      return #api.nvim_list_wins() > wins
    end, 10)
    vim.system = system
    local shown = api.nvim_buf_get_lines(0, 0, -1, false)
    eq(shown[#shown], '[javascript · exit 137]', 'run: a killed program does not show exit 0')
    if #api.nvim_list_wins() > wins then
      api.nvim_win_close(0, true)
    end
    api.nvim_buf_delete(buf, { force = true })
    require('color_my_ascii.config').setup({})
  end

  -- ---- run / format: a program that is not installed is a message -----------
  do
    require('color_my_ascii.config').setup({
      fence_run = { runners = { javascript = 'cma-no-such-program' } },
      fence_format = { formatters = { javascript = { 'cma-no-such-program' } } },
    })
    local buf = md_buf()
    api.nvim_win_set_cursor(0, { 4, 0 })
    -- `vim.system` raises for a program it cannot start; no process is needed to see that
    local system = vim.system
    vim.system = function(cmd) ---@diagnostic disable-line: duplicate-set-field
      error('ENOENT: no such file or directory (cmd): ' .. cmd[1])
    end
    for _, name in ipairs({ 'run', 'format' }) do
      local okrun, err = pcall(require('color_my_ascii.commands.fence.' .. name).run, {})
      ok(okrun, name .. ': a missing program does not raise: ' .. tostring(err))
    end
    vim.system = system
    local ns = api.nvim_create_namespace('ColorMyAsciiFenceFormat')
    eq(#api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}), 0, 'format: no anchor is left behind')
    api.nvim_buf_delete(buf, { force = true })
  end

  require('color_my_ascii.config').setup({})

  -- ---- --ansi / --html right after an edit ----------------------------------
  -- The repaint waits for the debounce; the colors of the old text would sit on the wrong characters.
  do
    local cma = require('color_my_ascii')
    cma.setup({ debounce = { min_delay = 60000, max_delay = 60000 } })
    local buf = H.scratch('markdown', { '```ascii', 'abc', '```' })
    cma.setup_buffer(buf)
    api.nvim_buf_set_lines(buf, 1, 2, false, { '+--+' })
    api.nvim_win_set_cursor(0, { 2, 0 })
    require('color_my_ascii.commands.fence.yank').run({ 'z', '--ansi' })
    ok(vim.fn.getreg('z'):find('\27[', 1, true) ~= nil, 'yank --ansi: the new text has its colors')

    api.nvim_buf_set_lines(buf, 1, 2, false, { '+==+' })
    local out = vim.fn.tempname() .. '.html'
    require('color_my_ascii.commands.fence.export').run({ out, '--html' })
    ok(table.concat(vim.fn.readfile(out)):find('<span', 1, true) ~= nil, 'export --html: so has the exported one')
    vim.fn.delete(out)
    api.nvim_buf_delete(buf, { force = true })
    cma.setup({ debounce = { min_delay = 50, max_delay = 1000 } })
  end
end
