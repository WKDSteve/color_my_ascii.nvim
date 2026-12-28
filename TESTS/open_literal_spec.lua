-- TESTS/open_literal_spec.lua — `:Fence export --open`, `:Fence open` and the generated helptags: a file or
-- directory is opened by its real name.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local api, uv = vim.api, vim.uv
  local config = require('color_my_ascii.config')
  local export = require('color_my_ascii.commands.fence.export')
  local open = require('color_my_ascii.commands.fence.open')
  local windows = vim.fn.has('win32') == 1

  local function slashes(path)
    return windows and (path:gsub('\\', '/')) or path
  end
  local root = vim.fn.tempname() .. '_cma_open'
  vim.fn.mkdir(root, 'p')
  root = slashes(assert(uv.fs_realpath(root)))

  local names = { 'plain', 'with space', 'Ünal~1', '$CMA_SPEC', 'a[1]', '{a,b}', '50% #1', "it's", '`x`' }
  if not windows then
    vim.list_extend(names, { 'a*b?', 'say "x|y"', 'two\nlines' })
  end

  local old = { env = vim.env.CMA_SPEC, cwd = uv.cwd(), hidden = vim.o.hidden, tempname = vim.fn.tempname }
  vim.env.CMA_SPEC = 'other'
  vim.o.hidden = true

  --- A block under the cursor, in the only window.
  ---@return integer
  local function block()
    vim.cmd('silent! tabonly | silent! only')
    local buf = H.scratch('markdown', { '```lua', 'a', '```' })
    vim.bo[buf].bufhidden = 'hide'
    api.nvim_win_set_cursor(0, { 2, 0 })
    return buf
  end

  --- `:Fence export <path> --open`; the name of the buffer in the current window.
  ---@param open_cmd string|nil
  ---@param path string
  ---@return string
  local function exported(open_cmd, path)
    config.setup({ fence_export = { open_cmd = open_cmd } })
    block()
    H.capture_notify(function()
      export.run({ path, '--open' })
    end)
    return slashes(api.nvim_buf_get_name(0))
  end

  local passed, err = pcall(function()
    -- ---- :Fence export --open ------------------------------------------------
    for i, name in ipairs(names) do
      local path = root .. '/' .. name .. i .. '.lua'
      eq(exported(nil, path), path, 'export --open: ' .. vim.inspect(name))
      eq(#api.nvim_tabpage_list_wins(0), 2, 'export --open: in a split')
    end

    -- ---- the configured command, with what may stand around it ---------------
    local last = names[#names]
    for i, case in ipairs({
      { 'edit', 1 },
      { 'split', 2 },
      { 'vs', 2 },
      { 'botright vsplit', 2 },
      { 'silent! keepalt split', 2 },
      { 'edit!', 1 },
      { '3split', 2, height = 3 },
      { 'belowright 20vsplit', 2, width = 20 },
      { 'tabedit', 1, tabs = 2 },
      { 'tab split', 1, tabs = 2 },
      { 'tabnew', 1, tabs = 2 },
      { 'drop', 1 },
    }) do
      local path = root .. '/' .. last .. '_cmd' .. i .. '.lua'
      eq(exported(case[1], path), path, case[1] .. ': the file')
      eq(#api.nvim_tabpage_list_wins(0), case[2], case[1] .. ': the windows')
      eq(#api.nvim_list_tabpages(), case.tabs or 1, case[1] .. ': the tab pages')
      if case.height then
        eq(api.nvim_win_get_height(0), case.height, case[1] .. ': the height')
      end
      if case.width then
        eq(api.nvim_win_get_width(0), case.width, case[1] .. ': the width')
      end
    end
    exported('botright vsplit', root .. '/right.lua')
    eq(api.nvim_win_get_position(0)[2] > 0, true, 'botright vsplit: on the right')
    eq(exported('vsplit +1', root .. '/with cmd.lua'), root .. '/with cmd.lua', 'a command with an argument of its own')
    ok(not exported('nosuchcommand', root .. '/none.lua'):find('none.lua', 1, true), 'an unknown one opens nothing')
    eq(vim.fn.filereadable(root .. '/none.lua'), 1, '...and the file is written')

    -- ---- a command with an argument of its own, names that begin with ` & ( ) ; ^
    -- Windows reads none of them behind a backslash separator, so this is where Windows was red.
    for i, c in ipairs({ '`', '&', '(', ')', ';', '^' }) do
      local dir = root .. '/' .. c .. 'dir' .. i
      vim.fn.mkdir(dir, 'p')
      local path = dir .. '/' .. c .. 'name.lua'
      eq(exported('vsplit +1', path), path, 'vsplit +1: ' .. c .. 'name.lua in ' .. c .. 'dir')
    end
    -- Elsewhere a backslash is part of a name. A pretended Windows shows what the command is given: "/".
    if not windows then
      local fence_path = require('color_my_ascii.commands.fence.path')
      local real_windows = fence_path.is_windows
      vim.fn.mkdir(root .. '/slash', 'p')
      ---@diagnostic disable-next-line: duplicate-set-field
      fence_path.is_windows = function()
        return true
      end
      local ran, got = pcall(exported, 'vsplit +1', root .. '/slash\\`name.lua')
      fence_path.is_windows = real_windows
      ok(ran, tostring(got))
      eq(got, root .. '/slash/`name.lua', 'on Windows the separator of the command is /')
    end

    -- ---- :Fence open ---------------------------------------------------------
    config.setup({})
    for i, name in ipairs(names) do
      local dir = root .. '/open' .. i .. name
      vim.fn.mkdir(dir, 'p')
      block()
      ---@diagnostic disable-next-line: duplicate-set-field
      vim.fn.tempname = function()
        return dir .. '/t'
      end
      local ran, why = pcall(open.run, { '--split' })
      vim.fn.tempname = old.tempname
      ok(ran, 'open: ' .. vim.inspect(name) .. ' ' .. tostring(why))
      eq(slashes(api.nvim_buf_get_name(0)), dir .. '/t.lua', 'open: ' .. vim.inspect(name))
      eq(api.nvim_buf_get_lines(0, 0, -1, false)[1], 'a', 'open: with the text of the block')
      api.nvim_buf_delete(0, { force = true })
    end

    -- ---- the helptags of a checkout in such a directory ----------------------
    vim.cmd.cd({ root, magic = { file = false, bar = false } })
    local source = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
    local code = vim.fn.readfile(source .. '/plugin/color_my_ascii_autodoc.lua', 'b')
    vim.list_extend(names, { 'x`mkdir marker`' })
    for i, name in ipairs(names) do
      local plugin = root .. '/tags' .. i .. name
      vim.fn.mkdir(plugin .. '/plugin', 'p')
      vim.fn.mkdir(plugin .. '/doc', 'p')
      vim.fn.writefile(code, plugin .. '/plugin/autodoc.lua', 'b')
      vim.fn.writefile({ '*cma-open-spec*' }, plugin .. '/doc/x.txt')
      local tags = plugin .. '/doc/tags'
      local function generated(since)
        dofile(plugin .. '/plugin/autodoc.lua')
        return vim.wait(2000, function()
          local st = uv.fs_stat(tags)
          return st ~= nil and st.mtime.sec > since
        end, 10)
      end
      ok(generated(0), 'helptags: ' .. vim.inspect(name))
      ok((vim.fn.readfile(tags)[1] or ''):find('^cma%-open%-spec\tx%.txt\t') ~= nil, 'helptags: the tag and its file')
      uv.fs_utime(tags, 1000000000, 1000000000)
      ok(generated(1000000000), 'helptags: older than the help file, ' .. vim.inspect(name))
      eq(slashes(assert(uv.cwd())), root, 'helptags: the working directory stays')
      eq(vim.env.CMA_SPEC, 'other', 'helptags: the environment stays')
    end
    eq(uv.fs_stat(root .. '/marker'), nil, 'no name was run as a command')
  end)

  vim.fn.tempname = old.tempname
  vim.env.CMA_SPEC, vim.o.hidden = old.env, old.hidden
  vim.cmd.cd({ old.cwd, magic = { file = false, bar = false } })
  config.setup({})
  vim.cmd('silent! tabonly | silent! only | enew!')
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if slashes(api.nvim_buf_get_name(buf)):sub(1, #root) == root then
      api.nvim_buf_delete(buf, { force = true })
    end
  end
  vim.fn.delete(root, 'rf')
  if not passed then
    error(err, 0)
  end
end
