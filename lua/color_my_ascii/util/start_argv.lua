---@module 'color_my_ascii.util.start_argv'
--- Windows looks for a bare program name in the current folder before $PATH, and so does `vim.system`, in the `cwd`
--- it is given: an interpreter of that name next to the edited file would be started in place of the installed one.
--- A start takes its argv from here (`lib.nvim.cross.executable.argv`). Without that, the argv is unchanged.

---@param argv string[]
---@return string[]
return function(argv)
  local ok, executable = pcall(require, 'lib.nvim.cross.executable')
  if ok and type(executable.argv) == 'function' then
    return executable.argv(argv)
  end
  return argv
end
