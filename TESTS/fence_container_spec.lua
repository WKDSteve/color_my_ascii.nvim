-- TESTS/fence_container_spec.lua — the :Fence actions on a block inside a list item or a quote.
--
-- The indent and the quote marker in front of every line belong to the list
-- item or the quote, not to the code: the code goes out without them and comes
-- back with them.
---@diagnostic disable: missing-fields, duplicate-set-field

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local config = require('color_my_ascii.config')
  if not require('color_my_ascii.parser_ts').markdown_available() then
    print('n/a  no markdown treesitter parser: blocks in quotes and list markers are not found')
    return
  end
  config.setup({
    fence_format = { formatters = { lua = { 'cma-fmt' } } },
    fence_run = { runners = { lua = 'cma-run' } },
  })

  local DOCS = {
    { '- item', '', '  ```lua', '  if a:', '    b()', '', '  ```', '', '- next' },
    { '1. ```lua', '   if a:', '     b()', '', '   ```', '2. next' },
    { '> ```lua', '> if a:', '>   b()', '>', '> ```', 'next' },
  }
  local CODE = 'if a:|  b()|'

  local function open_doc(doc)
    local buf = H.scratch('markdown', doc)
    vim.bo[buf].bufhidden = 'hide'
    for i, line in ipairs(doc) do
      if line:find('if a:', 1, true) then
        api.nvim_win_set_cursor(0, { i, 0 })
      end
    end
    return buf
  end
  local function text(buf)
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|')
  end

  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, 'p')
  local system = vim.system

  for n, doc in ipairs(DOCS) do
    local label = ('doc %d: '):format(n)
    local before = table.concat(doc, '|')
    local after = before:gsub('b%(%)', 'c()')

    -- yank
    local buf = open_doc(doc)
    require('color_my_ascii.commands.fence.yank').run({ 'z' })
    eq((vim.fn.getreg('z'):gsub('\n', '|')), CODE, label .. 'yank copies the code')

    -- export
    local file = dir .. '/' .. n .. '.lua'
    require('color_my_ascii.commands.fence.export').run({ file })
    eq(table.concat(vim.fn.readfile(file), '|') .. '|', CODE:gsub('|$', '') .. '|', label .. 'export writes the code')

    -- import
    vim.fn.writefile({ 'if a:', '  c()', '' }, file)
    require('color_my_ascii.commands.fence.import').run({ file })
    eq(text(buf), after, label .. 'import puts the prefix back')

    -- format
    buf = open_doc(doc)
    local sent, finish
    vim.system = function(_, opts, on_exit)
      sent, finish = opts.stdin, on_exit
    end
    require('color_my_ascii.commands.fence.format').run({})
    vim.system = system
    eq((sent:gsub('\n', '|')), CODE, label .. 'the formatter gets the code')
    finish({ code = 0, signal = 0, stdout = 'if a:\n  c()\n\n', stderr = '' })
    vim.wait(2000, function()
      return text(buf) ~= before
    end, 10)
    eq(text(buf), after, label .. 'the formatted code stays in the item or quote')

    -- run
    buf = open_doc(doc)
    local ran
    vim.system = function(cmd)
      ran = table.concat(vim.fn.readfile(cmd[#cmd]), '|')
      error('not started')
    end
    require('color_my_ascii.commands.fence.run').run({})
    vim.system = system
    eq(ran, CODE, label .. 'the interpreter gets the code')

    -- open + :w
    require('color_my_ascii.commands.fence.open').run({ '--split' })
    local tbuf = api.nvim_get_current_buf()
    eq(text(tbuf), CODE, label .. 'the split shows the code')
    api.nvim_buf_set_lines(tbuf, 1, 2, false, { '  c()' })
    require('color_my_ascii.commands.fence.open').sync(tbuf)
    eq(text(buf), after, label .. ':w puts the prefix back')
    api.nvim_buf_delete(tbuf, { force = true })
  end

  -- A line with less in front of it than the fence loses only what it has.
  local buf = open_doc({ '  ```lua', ' if a:', 'x', '\ty', '  ```' })
  require('color_my_ascii.commands.fence.yank').run({ 'z' })
  eq((vim.fn.getreg('z'):gsub('\n', '|')), 'if a:|x|y', 'a line indented less than the fence keeps its text')
  ok(api.nvim_buf_is_valid(buf), 'buffer still there')

  vim.fn.delete(dir, 'rf')
  config.setup({})
end
