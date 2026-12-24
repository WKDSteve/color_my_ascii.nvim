-- TESTS/fence_path_spec.lua — :Fence export / import: a completed path is read back as that very file.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  require('color_my_ascii.config').setup({})
  local fence = require('color_my_ascii.commands.fence')
  local fence_path = require('color_my_ascii.commands.fence.path')

  -- What follows holds for one system or the other, whatever this one is; the end of the file has the Windows cases.
  local is_windows = fence_path.is_windows
  eq(is_windows(), vim.fn.has('win32') == 1, 'the system is asked')
  local function on(windows)
    fence_path.is_windows = function()
      return windows
    end
  end
  on(false)

  local root = vim.fs.normalize(vim.fn.tempname()) .. '_cma_path'
  local old_cwd = vim.fn.getcwd()
  local old_env = vim.env.CMA_SPEC
  vim.fn.mkdir(root .. '/my dir/in ner', 'p')
  vim.fn.mkdir(root .. '/$CMA_SPEC dir', 'p')
  vim.env.CMA_SPEC = root .. '/my dir'

  -- `\$NAME` is a masked variable, but lib.nvim, which lists the files, reads a backslash on a real Windows as the
  -- separator: what goes on behind one is checked elsewhere only.
  local real_windows = vim.fn.has('win32') == 1
  local names = {
    'plain.js',
    'one two  three.js',
    'my dir/a b.js',
    'my dir/in ner/c.js',
    '$CMA_SPEC.js',
    'a $CMA_SPEC b.js',
    '${CMA_SPEC}.js',
    '%CMA_SPEC%.js',
    '$CMA_SPEC dir/x y.js',
    'cost$5.js',
    '$CMA_UNSET.js',
    '100%.js',
    '%.js',
    '#.js',
    '#1 a.js',
    "it's.js",
    "'q r.js",
    '~t.js',
    '--html',
    'br[1].js',
  }
  if vim.fn.has('win32') == 0 then -- no such names on Windows
    vim.list_extend(names, { '"q r.js', 'st*r.js' })
  end
  for _, name in ipairs(names) do
    vim.fn.writefile({ name }, root .. '/' .. name)
  end
  vim.cmd('cd ' .. vim.fn.fnameescape(root))

  local buf = H.scratch('markdown', { '```js', 'old', '```' })
  api.nvim_win_set_cursor(0, { 2, 0 })
  fence.register(buf)

  local function slashes(list)
    return vim.tbl_map(function(s)
      return (s:gsub('([^/])\\$', '%1/'))
    end, list)
  end

  --- What Neovim itself offers on `:Fence import <typed>`.
  local function offered(typed)
    return slashes(vim.fn.getcompletion('Fence import ' .. typed, 'cmdline'))
  end

  --- The content of the block after `:Fence import <arg>`.
  local function import(arg)
    api.nvim_buf_set_lines(buf, 0, -1, false, { '```js', 'old', '```' })
    api.nvim_win_set_cursor(0, { 2, 0 })
    H.capture_notify(function()
      vim.cmd('Fence import ' .. arg)
    end)
    return api.nvim_buf_get_lines(buf, 1, 2, false)[1]
  end

  -- ---- every name, from an empty argument and directory by directory -------
  do
    local seen = {}
    local function walk(typed)
      for _, item in ipairs(offered(typed)) do
        if item:sub(-1) == '/' then
          walk(item)
        else
          seen[import(item)] = true
        end
      end
    end
    walk('')
    for _, name in ipairs(names) do
      if not (real_windows and name:find('^%$CMA_SPEC dir/')) then
        ok(seen[name], 'completed from nothing and read back: ' .. name)
      end
    end
  end

  -- ---- from the start of a name --------------------------------------------
  for typed, want in pairs({
    ['one'] = 'one two  three.js',
    ['one\\ t'] = 'one two  three.js',
    ['my\\ dir/a'] = 'my dir/a b.js',
    ['$CMA_SPEC/a'] = 'my dir/a b.js', -- meant as the variable
    ['$CMA_SPEC.'] = '$CMA_SPEC.js',
    ['\\$CMA_SPEC.'] = '$CMA_SPEC.js',
    ['\\$CMA_SPEC\\ dir/x'] = '$CMA_SPEC dir/x y.js',
    ['$CMA_U'] = '$CMA_UNSET.js',
    ['cost$'] = 'cost$5.js',
    ['100%'] = '100%.js',
    ['#1'] = '#1 a.js',
    ['~t'] = '~t.js',
    ['br['] = 'br[1].js',
    -- inside of quotes the last blank does not start a new argument
    ['"one'] = 'one two  three.js',
    ['"one t'] = 'one two  three.js',
    ["'one two  th"] = 'one two  three.js',
    ['"my dir/a'] = 'my dir/a b.js',
    ['"my dir/in ner/'] = 'my dir/in ner/c.js',
    ['"$CMA_SPEC/a'] = 'my dir/a b.js',
    ['"$CMA_SPEC/in ner/c'] = 'my dir/in ner/c.js',
    ['"a $'] = 'a $CMA_SPEC b.js',
    ['"~t'] = '~t.js',
    ['"it'] = "it's.js",
  }) do
    if not (real_windows and typed:sub(1, 1) == '\\') then
      local items = offered(typed)
      eq(#items, 1, typed .. ': one file is offered')
      -- Neovim replaces what it takes for the argument: the text behind the last blank without a backslash
      local kept = typed:match('^(.*[^\\]%s)%S*$') or ''
      if typed:find('\\ ', 1, true) then
        kept = ''
      end
      eq(import(kept .. (items[1] or '')), want, typed .. ': read back')
    end
  end

  eq(#offered("'it"), 0, 'a name with the quote in it is not offered inside of that quote')
  eq(offered('"my')[1], '"my dir/', 'a directory leaves the quote open')

  -- ---- export takes the same names, and flags behind them --------------------
  do
    fence.execute([[export new\ \$CMA_SPEC.js --replace]])
    eq(vim.fn.filereadable(root .. '/new $CMA_SPEC.js'), 1, 'export: a masked path is the file of that name')
    ok(api.nvim_buf_get_lines(buf, 0, 1, false)[1]:find('new $CMA_SPEC.js', 1, true) ~= nil, 'export: the flag counts')
  end

  -- ---- a backslash is a separator on Windows ----------------------------------
  do
    local t = fence.tokenize([[import C:\dir\a.js --x]])
    eq(t[2], [[C:\dir\a.js]], 'tok: other backslashes stay')
    eq(t[3], '--x', 'tok: and end nothing')
    eq(fence.tokenize([[a\ b\  c]])[1], 'a b ', 'tok: masked blanks')
    eq(fence.tokenize([[a\ b\  c]])[2], 'c', 'tok: up to the next plain one')
    eq(fence.tokenize([[a\]])[1], [[a\]], 'tok: a backslash at the end')
    eq(fence_path.expand([[C:\$CMA_UNSET\a]]), [[C:\$CMA_UNSET\a]], 'expand: no mask before a name that is not set')
    eq(fence_path.expand([[\$CMA_SPEC/$CMA_SPEC]]), '$CMA_SPEC/' .. root .. '/my dir', 'expand: masked and not')
  end

  -- ---- Windows: a backslash before a reference is the separator ----------------
  on(true)
  do
    local dir = root .. '/my dir'
    eq(
      fence_path.expand([[C:\Users\%CMA_SPEC%\a.js]]),
      [[C:\Users\]] .. dir .. [[\a.js]],
      'Windows: \\%NAME% is replaced'
    )
    eq(fence_path.expand([[C:\$CMA_SPEC\a.js]]), [[C:\]] .. dir .. [[\a.js]], 'Windows: \\$NAME is replaced')
    eq(fence_path.expand([[C:\${CMA_SPEC}]]), [[C:\]] .. dir, 'Windows: \\${NAME} is replaced')
    eq(fence_path.expand([[C:\$CMA_UNSET\a]]), [[C:\$CMA_UNSET\a]], 'Windows: a name that is not set stays')
    local items = table.concat(offered(''), '|')
    ok(items:find('cost$5.js', 1, true) and items:find('$CMA_UNSET.js', 1, true), 'Windows: names that read back')
    eq(items:find('CMA_SPEC', 1, true), nil, 'Windows: a name that would be replaced is not offered')
    eq(#offered('$CMA_SPEC.'), 0, 'Windows: nor from its start')
    on(false)
    eq(fence_path.expand([[/x/\%CMA_SPEC%/a.js]]), '/x/%CMA_SPEC%/a.js', 'elsewhere: \\%NAME% is the text itself')
    eq(fence_path.expand([[/x/\${CMA_SPEC}]]), '/x/${CMA_SPEC}', 'elsewhere: \\${NAME}, too')
  end

  -- ---- Windows: a backslash before a blank ends a directory, not a mask --------
  on(true)
  do
    local t = fence.tokenize([[export C:\tmp\ --open]])
    eq(table.concat(t, '|'), [[export|C:\tmp\|--open]], 'Windows: the blank ends the path')
    t = fence.tokenize([[export "C:\my dir\a b.js" --open]])
    eq(table.concat(t, '|'), [[export|C:\my dir\a b.js|--open]], 'Windows: a path with blanks in quotes')
    t = fence.tokenize([[export 'C:\my dir\' --open]])
    eq(table.concat(t, '|'), [[export|C:\my dir\|--open]], 'Windows: a backslash before the closing quote')

    -- the first blank opens a quote, and the way goes on inside of it
    eq(offered('one')[1], '"one two  three.js"', 'Windows: a name with blanks comes in quotes')
    eq(import(offered('one')[1]), 'one two  three.js', 'Windows: and is read back')
    eq(offered('my')[1], '"my dir/', 'Windows: a directory leaves the quote open')
    eq((offered('"my dir/a')[1]:gsub('\\', '/')), 'dir/a b.js"', 'Windows: the rest of the path closes it')
    eq(import('"my dir/a b.js"'), 'my dir/a b.js', 'Windows: and is read back, too')
    eq(offered('plain')[1], 'plain.js', 'Windows: no quotes without a blank')
    eq(offered("'q")[1], nil, 'Windows: an open quote is an open quote')

    -- Neovim hands over `C:\tmp\ --o` as one argument
    local line = [[Fence export C:\tmp\ --o]]
    eq(fence.complete([[C:\tmp\ --o]], line, #line)[1], [[C:\tmp\ --open]], 'Windows: the flag is completed')
    line = [[Fence export C:\tmp\ "one t]]
    eq(fence.complete('t', line, #line)[1], 'two  three.js"', 'Windows: a quote behind it')
    line = [[Fence export C:\tmp\ "one]]
    eq(
      fence.complete([[C:\tmp\ "one]], line, #line)[1],
      [[C:\tmp\ "one two  three.js"]],
      'Windows: the start of a quote behind it'
    )

    on(false)
    t = fence.tokenize([[export /tmp/my\ dir/a.js --open]])
    eq(table.concat(t, '|'), 'export|/tmp/my dir/a.js|--open', 'elsewhere: a masked blank')
  end

  fence_path.is_windows = is_windows
  vim.env.CMA_SPEC = old_env
  vim.cmd('cd ' .. vim.fn.fnameescape(old_cwd))
  api.nvim_buf_delete(buf, { force = true })
  vim.fn.delete(root, 'rf')
end
