-- TESTS/start_argv_spec.lua — what `:Fence run` and `:Fence format` start goes through
-- `lib.nvim.cross.executable.argv`: the folder of the file is the working directory, and Windows would take a program
-- of that name lying there for the installed one.

return function(H)
  local util = require('color_my_ascii.commands.fence.util')
  local saved_executable, system = package.loaded['lib.nvim.cross.executable'], vim.system
  package.loaded['lib.nvim.cross.executable'] = {
    argv = function(argv)
      local out = vim.list_extend({}, argv)
      out[1] = 'resolved/' .. argv[1]
      return out
    end,
  }
  local started
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.system = function(cmd)
    started = cmd[1]
    return { wait = function() end, kill = function() end }
  end

  local ok, err = pcall(util.spawn, { 'python', '-' }, { text = true }, function() end)

  vim.system = system
  package.loaded['lib.nvim.cross.executable'] = saved_executable
  if not ok then
    error(err, 0)
  end
  H.eq(started, 'resolved/python', 'the start takes the resolved program')

  -- a program that is not installed: the message names it, not the path that stands for it
  -- (what vim.system raises then; no process is needed to see it)
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.system = function(cmd)
    error(("ENOENT: no such file or directory (cmd): '%s'"):format(cmd[1]))
  end
  local seen
  ok, err = pcall(function()
    seen = H.capture_notify(function()
      util.spawn({ 'zz-not-installed' }, { text = true }, function() end)
    end)
  end)
  vim.system = system
  if not ok then
    error(err, 0)
  end
  H.ok(H.notified(seen, 'cannot start zz-not-installed'), 'a missing program is reported by its name')
  H.ok(not vim.inspect(seen):find('not on PATH>', 1, true), 'without the stand-in path')
end
