-- TESTS/commands_spec.lua — the command modules that had no suite yet:
-- the two report commands, the blank-line formatter, the fence linter, the
-- scheme commands, and the shared `:Fence` helpers plus the two subcommands
-- that shell out.
--
-- No subprocess is started. `:Fence run` and `:Fence format` reach the outside
-- world through `vim.system`, which is a field on `vim` resolved at call time
-- -- so it is replaced for the duration of the check and what gets asserted is
-- the argv that *would* have been spawned, plus each branch of the completion
-- callback.

return function(H)
  local eq, ok = H.eq, H.ok

  -- The program of a start by its name: it may come with its folder in front (color_my_ascii.util.start_argv).
  local function program(cmd)
    return (vim.fs.basename((cmd[1]:gsub('\\', '/'))):gsub('%.%w+$', ''))
  end
  local config = require('color_my_ascii.config')

  config.setup({})

  -- ------------------------------------------------------- report commands
  --
  -- Both build a multi-line report and hand it to the notifier; what matters
  -- is that they survive every configuration they can be called in and that
  -- the numbers they quote come from the live configuration.

  local seen = H.capture_notify(function()
    require('color_my_ascii.commands.config').show_config()
  end)
  ok(H.notified(seen, 'Configuration'), 'show-config reports a configuration block')
  ok(H.notified(seen, '## Languages'), 'with a languages section')
  ok(H.notified(seen, '## Character Groups'), 'and a character groups section')
  ok(H.notified(seen, 'Threshold'), 'and the detection threshold while detection is on')
  ok(not H.notified(seen, 'Default highlight'), 'not the option default_hl, which has no effect')
  ok(H.notified(seen, 'Default text highlight'), 'but the one that colors the text')

  config.setup({ enable_language_detection = false })
  seen = H.capture_notify(function()
    require('color_my_ascii.commands.config').show_config()
  end)
  ok(not H.notified(seen, 'Threshold'), 'the detection section is omitted when detection is off')

  config.setup({})
  seen = H.capture_notify(function()
    require('color_my_ascii.commands.debug').show_debug_info()
  end)
  ok(H.notified(seen, 'Debug Info'), 'the debug report is produced')
  ok(H.notified(seen, 'Languages loaded'), 'listing the loaded languages')
  ok(H.notified(seen, 'Character lookup entries'), 'and the lookup sizes')

  -- ------------------------------------------------- ensure-blank-lines
  --
  -- `commands/format.lua` binds `local notify = vim.notify` at load time, so
  -- its messages are captured by reloading it behind the capture.

  ---@param lines string[]
  ---@return string[] result
  ---@return { msg: string, level: integer|nil }[] messages
  local function ensure_blank(lines)
    local buf = H.scratch('markdown', lines)
    vim.api.nvim_set_current_buf(buf)
    local messages = H.reload_notify({ 'color_my_ascii.commands.format' }, function(mods)
      mods['color_my_ascii.commands.format'].ensure_blank_lines()
    end)
    local result = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    vim.api.nvim_buf_delete(buf, { force = true })
    return result, messages
  end

  local result, messages = ensure_blank({ 'before', '```ascii', 'x', '```', 'after' })
  eq(result[1], 'before', 'text before the block is kept')
  eq(result[2], '', 'a blank line is inserted before the opening fence')
  eq(result[3], '```ascii', 'followed by the fence itself')
  ok(H.notified(messages, 'Added'), 'and the number of inserted lines is reported')

  -- Noted: the "Empty buffer" guard is unreachable. A Neovim buffer always has
  -- at least one line, so `#lines` is never 0 -- an emptied buffer takes the
  -- ordinary path and reports "no changes needed".
  local emptied
  emptied, messages = ensure_blank({})
  eq(table.concat(emptied, '|'), '', 'an emptied buffer is still a one-line buffer')
  ok(not H.notified(messages, 'Empty buffer'), 'so it never reaches the empty-buffer guard')
  ok(H.notified(messages, 'No changes needed'), 'it takes the ordinary path instead')

  result = ensure_blank({ '```ascii', 'x', '```' })
  eq(result[1], '```ascii', 'a fence on the very first line gets no blank line above it')

  -- ------------------------------------------------------------ regression
  --
  -- The command promises blank lines *around* a fenced block. It used to
  -- insert them INSIDE it as well, editing the block's content: the scanner
  -- treated every fence line alike and, for each, consumed the following line
  -- and appended a blank after it. For an opening fence that following line is
  -- the block's FIRST CONTENT LINE, so a blank row was pushed into the middle
  -- of the art and a second one in front of the closing fence -- a destructive
  -- edit of the very blocks this plugin exists to highlight, reachable from
  -- `:ColorMyAscii ensure-blank-lines` and from the optional keymap. The walk
  -- tracks open vs. close now.

  result = ensure_blank({ 'before', '```ascii', '+-+', '|x|', '+-+', '```', 'after' })
  eq(
    table.concat(result, '|'),
    'before||```ascii|+-+|\124x\124|+-+|```||after',
    'the art is spaced from its surroundings and otherwise untouched'
  )
  eq(result[4], '+-+', 'the first content line stays put...')
  eq(result[5], '|x|', '...and is still followed by the next one')
  eq(result[7], '```', 'the closing fence directly follows the last content line')

  -- And it is idempotent: an already-spaced block is a no-op, not two more
  -- rows.
  -- a shorter fence inside a longer one is content: nothing may be inserted there
  local nested = { '', '````markdown', 'text', '```lua', 'x', '```', 'more', '````', '' }
  result = ensure_blank(nested)
  eq(table.concat(result, '\n'), table.concat(nested, '\n'), 'a nested fence stays as it is')

  result, messages = ensure_blank({ '', '```ascii', 'x', '```', '' })
  eq(table.concat(result, '|'), '|```ascii|x|```|', 'an already-spaced block is left alone')
  ok(H.notified(messages, 'No changes needed'), 'and reported as a no-op')

  -- A buffer with no fence line at all needs nothing either.
  result, messages = ensure_blank({ 'just prose', 'and more prose' })
  ok(H.notified(messages, 'No changes needed'), 'a buffer without fences needs nothing')
  eq(table.concat(result, '|'), 'just prose|and more prose', 'and is left untouched')

  -- Text that looks like a fence and is none, and a fence that does not look like one: reading either wrong
  -- turned inside and outside around for the rest of the buffer.
  if require('color_my_ascii.parser_ts').markdown_available() then
    result = ensure_blank({ '```code``` in a sentence', 'text', '```lua', 'a', '```', 'x' })
    eq(
      table.concat(result, '|'),
      '```code``` in a sentence|text||```lua|a|```||x',
      'inline code at the start of a line opens no block'
    )
    result = ensure_blank({ '- ```sh', '  a', '  ```', 'text', '```lua', 'a', '```', 'x' })
    eq(
      table.concat(result, '|'),
      '- ```sh|  a|  ```||text||```lua|a|```||x',
      'a block behind a list marker: nothing goes into it'
    )
    result = ensure_blank({ '> q', '> ```', '> a', '> ```', '> q' })
    eq(table.concat(result, '|'), '> q|> ```|> a|> ```|> q', 'a quote is not split')
  else
    print('n/a  no markdown treesitter parser: list markers and quotes are not read')
  end

  -- --------------------------------------------------------- check-fences

  ---@param lines string[]
  ---@return { msg: string, level: integer|nil }[]
  local function check_fences(lines)
    local buf = H.scratch('markdown', lines)
    vim.api.nvim_set_current_buf(buf)
    local msgs = H.reload_notify({ 'color_my_ascii.commands.fence_check' }, function(mods)
      mods['color_my_ascii.commands.fence_check'].check_current_buffer()
    end)
    vim.api.nvim_buf_delete(buf, { force = true })
    return msgs
  end

  local checked = check_fences({ '```ascii', 'x', '```' })
  ok(H.notified(checked, 'No unmatched'), 'a balanced buffer is clean')

  checked = check_fences({ '```code``` in a sentence', '```lua', 'a', '```' })
  ok(H.notified(checked, 'No unmatched'), 'inline code at the start of a line is no open fence')

  checked = check_fences({ '```ascii', 'x' })
  ok(H.notified(checked, 'without matching closing fence'), 'an unclosed block is reported')
  ok(H.notified(checked, 'Line 1'), 'naming the line it was opened on')

  checked = check_fences({ '````ascii', 'x', '```', 'y', '````' })
  ok(H.notified(checked, 'too short to close'), 'a fence too short to close is reported')

  checked = check_fences({ 'no fences at all' })
  ok(H.notified(checked, 'No unmatched'), 'a buffer without fences is clean')

  checked = check_fences({ '~~~', 'x', '~~~' })
  ok(H.notified(checked, 'No unmatched'), 'tilde fences are understood too')

  -- ----------------------------------------------------- scheme commands

  local schemes = require('color_my_ascii.commands.schemes')
  local names = schemes.get_scheme_names()
  ok(vim.tbl_contains(names, 'nord'), 'the command module knows the registered schemes')
  ok(schemes.get_scheme_names() ~= names, 'and hands back a copy each time')
  eq(
    #names,
    #require('color_my_ascii.scheme_loader').get_available_schemes(),
    'sourced from the loader, not a second list'
  )

  seen = H.capture_notify(function()
    schemes.list_schemes()
  end)
  ok(H.notified(seen, 'Available Color Schemes'), 'list_schemes reports the catalogue')
  ok(H.notified(seen, 'nord'), 'including each name')

  seen = H.capture_notify(function()
    schemes.switch_scheme('nord')
  end)
  ok(H.notified(seen, 'Switched to scheme: nord'), 'switch_scheme applies a known scheme')

  require('color_my_ascii.bindings.usrcmds').enable()
  local real_switch, switched = schemes.switch_scheme, {}
  schemes.switch_scheme = function(name)
    switched[#switched + 1] = name
  end
  seen = H.capture_notify(function()
    pcall(vim.cmd, 'ColorMyAscii schemes switch nord light')
    vim.wait(50) -- the refusal is said a tick later
  end)
  schemes.switch_scheme = real_switch
  eq(#switched, 0, 'a word no argument takes: the scheme is not switched')
  ok(H.notified(seen, "unexpected argument: 'light'"), '...and the word is named')

  -- LUA-87 regression: a scheme switch must not silently reset options the
  -- user passed to their own setup() that the chosen scheme doesn't mention.
  config.setup({ fence_line_highlight = { enable = false }, comment_ascii = { enable = true } })
  seen = H.capture_notify(function()
    schemes.switch_scheme('nord')
  end)
  ok(H.notified(seen, 'Switched to scheme: nord'), 'switch_scheme still applies the scheme')
  eq(config.get().fence_line_highlight.enable, false, "an option nord.lua doesn't mention survives the switch")
  eq(config.get().comment_ascii.enable, true, 'so does another one')
  eq(config.get().enable_bracket_highlighting, false, "and the scheme's own keys still win")
  config.setup({})

  seen = H.capture_notify(function()
    schemes.switch_scheme('nosuchscheme')
  end)
  ok(H.notified(seen, 'Unknown scheme'), 'and reports an unknown one')
  ok(H.notified(seen, 'Available:'), 'listing what it could have been')

  seen = H.capture_notify(function()
    schemes.switch_scheme('')
  end)
  ok(H.notified(seen, 'Usage:'), 'an empty name gets the usage line')

  config.setup({})

  -- The picker, on the stand-in of lib.nvim.pick. The real list is in the sheet cma.schemes-pick.
  do
    local fake = require('lib.nvim.pick').testing.fake()
    local function list()
      return fake.calls[#fake.calls].opts
    end
    local function entry(name)
      for _, item in ipairs(list().items) do
        if item.name == name then
          return item
        end
      end
    end

    local plugin = require('color_my_ascii')
    plugin.setup({ scheme = 'default', comment_ascii = { enable = true } })

    schemes.pick_scheme()
    eq(#list().items, #names, 'the list has every scheme')
    eq(list().text(entry('nord')), 'nord', 'found by its name')
    ok(list().format(entry('nord')):find('^nord%s'), 'which is what a row begins with')
    fake:move(entry('nord'))
    eq(config.last_opts().scheme, 'nord', 'the selected scheme shows while the picker is open')
    fake:move(entry('matrix'))
    eq(config.last_opts().scheme, 'matrix', 'and follows the selection')
    seen = H.capture_notify(function()
      fake:move(nil)
    end)
    eq(#seen, 0, 'a word without a match raises nothing')
    eq(config.last_opts().scheme, 'matrix', 'and stays when nothing matches the typed words')
    fake:cancel()
    eq(config.last_opts().scheme, 'default', 'closing without a choice brings back the scheme from before')

    seen = H.capture_notify(function()
      schemes.pick_scheme()
      fake:move(entry('nord'))
      fake:pick(entry('nord'))
    end)
    eq(config.last_opts().scheme, 'nord', 'the chosen scheme is applied')
    eq(config.get().comment_ascii.enable, true, "on top of the user's own options")
    ok(H.notified(seen, 'Applied scheme: nord'), 'and named')

    schemes.pick_scheme()
    fake:pick(entry('matrix'))
    eq(config.last_opts().scheme, 'matrix', 'a list that does not follow the cursor still applies the choice')

    local kept = config.last_opts()
    schemes.pick_scheme()
    fake:cancel()
    eq(config.last_opts(), kept, 'dismissed before a row was there: nothing changes')

    schemes.pick_scheme()
    fake:move(entry('nord'))
    fake:cancel()
    schemes.switch_scheme('default')
    eq(config.get().overrides['┌'], nil, 'after a cancelled preview a switch leaves nothing of the scheme before')

    -- a list opened over the open one
    schemes.switch_scheme('default')
    local function over(first_over, answer)
      schemes.switch_scheme('default')
      schemes.pick_scheme()
      local below = list()
      fake:move(entry('nord'))
      if first_over == 'before' then -- Telescope closes the one below while the next one opens
        vim.schedule(below.on_cancel)
      end
      schemes.pick_scheme()
      vim.wait(20)
      fake:move(entry('matrix'))
      if first_over == 'middle' then
        below.on_cancel()
        eq(config.last_opts().scheme, 'matrix', 'the end of the list below leaves the one above alone')
      end
      answer()
      if first_over == 'after' then
        eq(config.last_opts().scheme, 'default', 'the upper one takes its preview away')
        below.on_cancel()
      end
      return config.last_opts().scheme
    end
    local function dismiss()
      fake:cancel()
    end
    for _, when in ipairs({ 'before', 'middle', 'after' }) do
      eq(over(when, dismiss), 'default', 'both dismissed, the lower one ' .. when .. ': the scheme from before')
    end
    schemes.switch_scheme('nord')
    eq(config.get().overrides['╔'], nil, 'and the next switch builds on the own options')
    H.capture_notify(function()
      schemes.switch_scheme('default')
      schemes.pick_scheme()
      local below = list()
      fake:move(entry('nord'))
      schemes.pick_scheme()
      fake:move(entry('matrix'))
      fake:pick(entry('matrix'))
      below.on_cancel()
    end)
    eq(config.last_opts().scheme, 'matrix', 'a choice stays when the list below is dismissed later')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    fake:cancel()
    eq(config.last_opts().scheme, 'matrix', 'and is what the next list goes back to')
    H.capture_notify(function()
      schemes.switch_scheme('default')
      schemes.pick_scheme()
      local below = list()
      fake:move(entry('nord'))
      schemes.pick_scheme()
      fake:pick(entry('matrix'))
      below.on_move(entry('dracula'))
      eq(config.last_opts().scheme, 'dracula', 'the list below goes on')
      below.on_cancel()
    end)
    eq(config.last_opts().scheme, 'matrix', 'a choice stays when the list below is moved in and dismissed')
    schemes.switch_scheme('default')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    schemes.pick_scheme() -- fzf-lua: the list below is gone without a word
    fake:move(entry('matrix'))
    fake:cancel()
    eq(config.last_opts().scheme, 'default', 'the lower one never told its end: the scheme from before all the same')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    local below = list()
    schemes.pick_scheme() -- snacks: the upper one never shows
    below.on_cancel()
    eq(config.last_opts().scheme, 'default', 'the upper one never showed a row: the same')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    schemes.switch_scheme('matrix')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    fake:cancel()
    eq(config.last_opts().scheme, 'matrix', 'a list that never told its end does not count')

    -- the options set while a list shows a preview
    schemes.switch_scheme('default')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    schemes.switch_scheme('matrix')
    fake:cancel()
    eq(config.last_opts().scheme, 'matrix', 'a switch while the list is open stays when it is dismissed')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    fake:cancel()
    eq(config.last_opts().scheme, 'matrix', 'and is what the next list goes back to')
    schemes.pick_scheme()
    fake:move(entry('nord'))
    plugin.setup({ scheme = 'dracula', comment_ascii = { enable = false } })
    fake:cancel()
    eq(config.last_opts().scheme, 'dracula', 'so does a setup() of the user')
    schemes.switch_scheme('nord')
    eq(config.get().comment_ascii.enable, false, 'and the next switch builds on it')
    plugin.setup({ scheme = 'default', comment_ascii = { enable = true } })
    schemes.pick_scheme()
    fake:move(entry('nord'))
    schemes.switch_scheme('matrix')
    fake:move(entry('nord'))
    fake:cancel()
    eq(config.last_opts().scheme, 'matrix', 'moved on after the switch: back to the switched one')

    schemes.switch_scheme('default')
    schemes.pick_scheme()
    local setup = plugin.setup
    plugin.setup = function(opts)
      setup(opts)
      error('half a scheme')
    end
    H.capture_notify(function()
      fake:move(entry('nord'))
    end)
    plugin.setup = setup
    fake:cancel()
    eq(config.last_opts().scheme, 'default', 'a scheme that fails is taken back, too')

    -- pickers.nvim's engine first, then Telescope, then the list of lib.nvim
    fake:engines({ telescope = 'not installed', kit = 'not today' })
    seen = H.capture_notify(function()
      schemes.pick_scheme()
    end)
    ok(H.notified(seen, 'did not open'), 'no list: said, not silent')
    ok(H.notified(seen, 'telescope: not installed'), 'and why')
    fake:restore()
    config.setup({})
  end

  -- ------------------------------------------------------- fence helpers

  local util = require('color_my_ascii.commands.fence.util')

  eq(util.ext_for('lua'), 'lua', 'a known language maps to its extension')
  eq(util.ext_for('TypeScript'), 'ts', 'the tag is trimmed and lowercased')
  eq(util.ext_for('nosuchlang'), 'txt', 'an unknown tag falls back to txt')
  eq(util.ext_for(nil), 'txt', 'and so does no tag at all')

  config.setup({ fence_export = { ext_map = { zzlang = 'zz' } } })
  eq(util.ext_for('zzlang'), 'zz', 'a user ext_map entry is honoured')
  config.setup({})

  eq(util.filetype_for('py'), 'python', 'a short tag maps to its filetype')
  eq(util.filetype_for('lua'), 'lua', 'a tag that is already a filetype passes through')
  eq(util.filetype_for(nil), '', 'no tag maps to no filetype')

  local tags = util.lang_tags()
  ok(vim.tbl_contains(tags, 'lua'), 'the tag list covers the extension table')
  ok(vim.tbl_contains(tags, 'vimscript'), 'and the fence language map')
  local sorted_tags = vim.deepcopy(tags)
  table.sort(sorted_tags)
  eq(table.concat(tags, ','), table.concat(sorted_tags, ','), 'and is sorted')

  local unnamed = H.scratch('markdown', { 'x' })
  eq(util.cwd_for(unnamed), vim.fn.getcwd(), 'an unnamed buffer runs in the editor cwd')
  local doc_dir = vim.fn.tempname()
  vim.api.nvim_buf_set_name(unnamed, doc_dir .. '/doc.md')
  eq(util.cwd_for(unnamed), vim.fn.getcwd(), 'a directory that does not exist cannot be a cwd')
  vim.fn.mkdir(doc_dir, 'p')
  eq(
    util.cwd_for(unnamed),
    vim.fn.fnamemodify(vim.api.nvim_buf_get_name(unnamed), ':p:h'),
    'a named one in its own directory'
  )
  vim.fn.delete(doc_dir, 'rf')
  vim.api.nvim_buf_delete(unnamed, { force = true })

  -- current_block resolves from the cursor, fence lines included.
  local fbuf = H.scratch('markdown', { 'prose', '```lua', 'local x = 1', '```', 'more' })
  vim.api.nvim_set_current_buf(fbuf)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  local cbuf, block = util.current_block()
  eq(cbuf, fbuf, 'current_block answers for the current buffer')
  eq(block.lang, 'lua', 'and finds the block under the cursor')
  eq(table.concat(util.content(cbuf, block), '\n'), 'local x = 1', 'content() returns the interior')
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  ok(util.current_block() ~= nil, 'the opening fence line counts as "under the cursor"')
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  local _, none = util.current_block()
  ok(none == nil, 'prose outside a block does not')

  -- ------------------------------------------------- :Fence run (no spawn)

  local run_mod = require('color_my_ascii.commands.fence.run')
  local fmt_mod = require('color_my_ascii.commands.fence.format')

  ---@param fn fun()
  ---@return { cmd: string[], opts: table, on_exit: fun(res: table) }[] calls
  ---@return { msg: string, level: integer|nil }[] messages
  local function without_spawning(fn)
    local calls = {}
    local original = vim.system
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.system = function(cmd, opts, on_exit)
      calls[#calls + 1] = { cmd = cmd, opts = opts, on_exit = on_exit }
      return { wait = function() end, kill = function() end, pid = -1 }
    end
    local msgs
    local run_ok, err = pcall(function()
      msgs = H.capture_notify(fn)
    end)
    vim.system = original
    if not run_ok then
      error(err, 0)
    end
    return calls, msgs
  end

  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  local calls
  calls, messages = without_spawning(function()
    run_mod.run({})
  end)
  eq(#calls, 0, ':Fence run with no block under the cursor spawns nothing')
  ok(H.notified(messages, 'no fenced block under the cursor'), 'and says so')

  local nolang = H.scratch('markdown', { '```zznolang', 'x', '```' })
  vim.api.nvim_set_current_buf(nolang)
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  calls, messages = without_spawning(function()
    run_mod.run({})
  end)
  eq(#calls, 0, 'a language with no runner spawns nothing')
  ok(H.notified(messages, 'no runner configured'), 'and points at the config key')
  vim.api.nvim_buf_delete(nolang, { force = true })

  vim.api.nvim_set_current_buf(fbuf)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  calls = without_spawning(function()
    run_mod.run({})
  end)
  eq(#calls, 1, 'a lua block would spawn exactly one process')
  eq(program(calls[1].cmd), 'lua', 'with the built-in lua runner')
  eq(#calls[1].cmd, 2, 'and one argument')
  ok(calls[1].cmd[2]:sub(-4) == '.lua', "a temp file carrying the block's own extension")
  eq(vim.fn.filereadable(calls[1].cmd[2]), 1, 'which really holds the block content')
  eq(vim.fn.readfile(calls[1].cmd[2])[1], 'local x = 1', 'verbatim')
  eq(calls[1].opts.cwd, util.cwd_for(fbuf), 'and an explicit cwd resolved from the buffer')
  vim.fn.delete(calls[1].cmd[2])

  -- The completion callback renders stdout, stderr and the exit code into a
  -- scratch split.
  local windows_before = #vim.api.nvim_list_wins()
  calls[1].on_exit({ stdout = 'hello\n', stderr = 'oops\n', code = 3 })
  vim.wait(200, function()
    return #vim.api.nvim_list_wins() > windows_before
  end)
  local out_lines = vim.api.nvim_buf_get_lines(vim.api.nvim_get_current_buf(), 0, -1, false)
  eq(out_lines[1], 'hello', 'stdout is shown')
  ok(vim.tbl_contains(out_lines, '─── stderr ───'), 'stderr gets its own separator')
  ok(vim.tbl_contains(out_lines, 'oops'), 'and is shown below it')
  eq(out_lines[#out_lines], '[lua · exit 3]', 'the exit code is the last line')
  vim.cmd('close')

  -- A user-declared runner replaces the built-in one, string form included.
  config.setup({ fence_run = { runners = { lua = { 'zzrunner', '--flag' } } } })
  vim.api.nvim_set_current_buf(fbuf)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  calls = without_spawning(function()
    run_mod.run({})
  end)
  eq(program(calls[1].cmd), 'zzrunner', 'a configured runner wins over the built-in')
  eq(calls[1].cmd[2], '--flag', 'keeping its arguments')
  vim.fn.delete(calls[1].cmd[3])

  config.setup({ fence_run = { runners = { lua = 'zzrunner --split-me' } } })
  calls = without_spawning(function()
    run_mod.run({})
  end)
  eq(program(calls[1].cmd), 'zzrunner', 'a string runner is split on whitespace')
  eq(calls[1].cmd[2], '--split-me', 'into separate argv entries')
  vim.fn.delete(calls[1].cmd[3])
  config.setup({})

  -- ---------------------------------------------- :Fence format (no spawn)

  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  calls, messages = without_spawning(function()
    fmt_mod.run({})
  end)
  eq(#calls, 0, ':Fence format with no block spawns nothing')
  ok(H.notified(messages, 'no fenced block under the cursor'), 'and says so')

  local unformattable = H.scratch('markdown', { '```zznolang', 'x', '```' })
  vim.api.nvim_set_current_buf(unformattable)
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  calls, messages = without_spawning(function()
    fmt_mod.run({})
  end)
  eq(#calls, 0, 'a language with no formatter spawns nothing')
  ok(H.notified(messages, 'no formatter configured'), 'and points at the config key')
  vim.api.nvim_buf_delete(unformattable, { force = true })

  vim.api.nvim_set_current_buf(fbuf)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  calls = without_spawning(function()
    fmt_mod.run({})
  end)
  eq(#calls, 1, 'a lua block would spawn the configured formatter')
  eq(program(calls[1].cmd), 'stylua', 'the built-in lua formatter')
  eq(calls[1].opts.stdin, 'local x = 1', 'fed the block interior on stdin')
  eq(calls[1].opts.cwd, util.cwd_for(fbuf), 'with an explicit cwd')

  local replaced = false
  calls[1].on_exit({ stdout = 'local x = 2\nlocal y = 3\n', stderr = '', code = 0 })
  vim.wait(200, function()
    replaced = vim.api.nvim_buf_get_lines(fbuf, 2, 3, false)[1] == 'local x = 2'
    return replaced
  end)
  ok(replaced, "a clean exit replaces the interior with the formatter's output")
  eq(vim.api.nvim_buf_get_lines(fbuf, 3, 4, false)[1], 'local y = 3', 'including added lines')
  eq(vim.api.nvim_buf_get_lines(fbuf, 4, 5, false)[1], '```', 'and the closing fence moves down with it')

  -- A non-zero exit leaves the buffer untouched and reports the stderr.
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  calls = without_spawning(function()
    fmt_mod.run({})
  end)
  local before_fail = vim.api.nvim_buf_get_lines(fbuf, 0, -1, false)
  local failure = H.capture_notify(function()
    calls[1].on_exit({ stdout = '', stderr = 'syntax error', code = 1 })
    vim.wait(100, function()
      return false
    end)
  end)
  ok(H.notified(failure, 'formatter failed'), 'a non-zero exit is reported')
  eq(
    table.concat(vim.api.nvim_buf_get_lines(fbuf, 0, -1, false), '|'),
    table.concat(before_fail, '|'),
    'and the buffer is left exactly as it was'
  )

  -- ERR-30 regression: an edit made inside the block between spawn and the
  -- formatter's callback must not be silently overwritten by output computed
  -- from the pre-edit text -- the position-tracking extmarks only defend
  -- against lines shifting, not against the interior itself changing.
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  calls = without_spawning(function()
    fmt_mod.run({})
  end)
  eq(calls[1].opts.stdin, 'local x = 2\nlocal y = 3', 'formatter spawned on the current interior')
  vim.api.nvim_buf_set_lines(fbuf, 2, 3, false, { 'local x = 999 -- edited mid-format' })
  local stale = H.capture_notify(function()
    calls[1].on_exit({ stdout = 'local x = formatted\nlocal y = formatted\n', stderr = '', code = 0 })
    vim.wait(100, function()
      return false
    end)
  end)
  ok(
    H.notified(stale, 'block content changed while formatting'),
    'a mid-flight edit is reported, not silently replaced'
  )
  eq(
    vim.api.nvim_buf_get_lines(fbuf, 2, 3, false)[1],
    'local x = 999 -- edited mid-format',
    'the buffer keeps the edit made while the formatter was running'
  )

  vim.api.nvim_buf_delete(fbuf, { force = true })
  config.setup({})
end
