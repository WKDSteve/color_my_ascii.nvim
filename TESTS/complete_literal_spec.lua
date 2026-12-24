-- TESTS/complete_literal_spec.lua — completion of the `:Fence export` / `import` path: names are taken literally.
--
-- Real folders in a temp directory, which is the working directory meanwhile.

return function(H)
  local uv = vim.uv or vim.loop
  local fence_path = require('color_my_ascii.commands.fence.path')
  -- inside a quote no blank needs a backslash
  local function complete(text)
    return vim.tbl_map(function(item)
      return (item:gsub('"$', ''))
    end, fence_path.complete(text, { quote = '"', text = text }))
  end

  local base = vim.fn.tempname()
  vim.fn.mkdir(base, 'p')
  base = (assert(uv.fs_realpath(base)):gsub('\\', '/'))

  local names = {
    'x`mkdir marker`',
    "it's $(mkdir marker)",
    'app [old]',
    '{a,b}',
    '50% #1',
    'with space',
    'Ünal',
  }
  if vim.fn.has('win32') == 0 then
    vim.list_extend(names, { 'say "hi"', 'a*b?', 'two\nlines' })
  end
  for _, name in ipairs(names) do
    vim.fn.mkdir(base .. '/' .. name .. '/sub', 'p')
    vim.fn.writefile({ 'x' }, base .. '/' .. name .. '/a.js')
  end

  local cwd = uv.cwd()
  local module = 'lib.nvim.fs.complete_path'
  local home = uv.os_homedir
  local passed, err = pcall(function()
    vim.cmd.cd({ base, magic = { file = false, bar = false } })
    for _, name in ipairs(names) do
      if not name:find('"', 1, true) then -- cannot be written inside of that quote
        local label = vim.inspect(name)
        H.eq(table.concat(complete(name .. '/'), '|'), name .. '/a.js|' .. name .. '/sub/', label .. ' as the folder')
        H.eq(table.concat(complete(name), '|'), name .. '/', label .. ' as the last part')
      end
    end

    uv.os_homedir = function()
      return base
    end
    H.eq(table.concat(complete('~/with'), '|'), '~/with space/', '~ stays as typed')
    uv.os_homedir = home

    H.eq(uv.fs_stat(base .. '/marker'), nil, 'no name was run as a command')

    -- a lib.nvim without the function: nothing is offered
    local loaded, preload = package.loaded[module], package.preload[module]
    package.loaded[module] = nil
    package.preload[module] = function()
      error('not in this lib.nvim')
    end
    local asked, got = pcall(complete, 'with')
    package.loaded[module], package.preload[module] = loaded, preload
    H.ok(asked, 'an older lib.nvim raises nothing: ' .. tostring(got))
    H.eq(#got, 0, 'an older lib.nvim offers nothing')
  end)

  uv.os_homedir = home
  vim.cmd.cd({ cwd, magic = { file = false, bar = false } })
  vim.fn.delete(base, 'rf')
  if not passed then
    error(err, 0)
  end
end
