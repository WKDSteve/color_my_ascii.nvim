---@module 'color_my_ascii.commands.fence.run'
--- `:Fence run` — execute the fenced block with its language's interpreter and
--- show stdout/stderr in a scratch split. Runners are configurable via
--- `config.fence_run.runners` (language tag -> command as string or string[]).
local M = {}

local api = vim.api
local util = require('color_my_ascii.commands.fence.util')

--- Built-in interpreters. A string is split on spaces; the temp file is appended.
---@type table<string, string|string[]>
local RUNNERS = {
  python = 'python3',
  py = 'python3',
  javascript = 'node',
  js = 'node',
  node = 'node',
  typescript = 'ts-node',
  ts = 'ts-node',
  lua = 'lua',
  bash = 'bash',
  sh = 'sh',
  zsh = 'zsh',
  fish = 'fish',
  ruby = 'ruby',
  rb = 'ruby',
  perl = 'perl',
  pl = 'perl',
  php = 'php',
  r = 'Rscript',
  julia = 'julia',
  jl = 'julia',
  go = 'go run',
  raku = 'raku',
}

--- Is the user still where the block was run: in window `win` showing `buf`?
--- The output split of another run takes the focus itself, so being in one is
--- no moving on, as long as `win` beside it still shows `buf`. Having begun to
--- type or to select is: the split would end it or take the keys.
---@internal
---@param win integer
---@param buf integer
---@return boolean
local function still_here(win, buf)
  if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
    return false
  end
  if api.nvim_get_mode().mode:sub(1, 1) ~= 'n' then
    return false
  end
  if api.nvim_get_current_win() == win then
    return true
  end
  return vim.b.color_my_ascii_fence_output == true and api.nvim_win_get_tabpage(win) == api.nvim_get_current_tabpage()
end

--- Open a split on `b` for a user who went on to something else: below `win` if
--- it still shows `buf`, else at the bottom of the current tab page. The focus
--- stays where it is.
---@internal
---@param b integer
---@param win integer
---@param buf integer
---@return integer winid
local function open_beside(b, win, buf)
  if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
    -- raises when `win` is too low to be split
    local opened, new = pcall(api.nvim_open_win, b, false, { split = 'below', win = win })
    if opened then
      return new
    end
  end
  return api.nvim_open_win(b, false, { split = 'below', win = -1 })
end

--- Render an interpreter's stdout/stderr/exit-code into a scratch split. It gets
--- the focus only if the user is still where the block was run.
---@internal
---@param win integer Where the block was run
---@param buf integer What `win` showed then
---@param lang string
---@param res table Completion result from `vim.system` (`stdout`/`stderr`/`code`)
local function show_output(win, buf, lang, res)
  local lines = {}
  local function add(s)
    if s and s ~= '' then
      for _, l in ipairs(vim.split(s:gsub('\n$', ''), '\n')) do
        lines[#lines + 1] = l
      end
    end
  end
  add(res.stdout)
  if res.stderr and res.stderr ~= '' then
    lines[#lines + 1] = '─── stderr ───'
    add(res.stderr)
  end
  lines[#lines + 1] = ('[%s · exit %d]'):format(lang, util.exit_code(res))

  local b = api.nvim_create_buf(false, true)
  local shown
  if still_here(win, buf) then
    vim.cmd('botright split')
    shown = api.nvim_get_current_win()
    api.nvim_win_set_buf(shown, b)
  else
    shown = open_beside(b, win, buf)
  end
  vim.bo[b].buftype = 'nofile'
  vim.bo[b].bufhidden = 'wipe'
  vim.bo[b].swapfile = false
  vim.b[b].color_my_ascii_fence_output = true
  api.nvim_buf_set_lines(b, 0, -1, false, lines)
  -- not `nvim_win_set_height` (deprecated in 0.13), and `nvim_win_resize` is 0.13 only
  api.nvim_win_set_config(shown, { height = math.min(#lines + 1, 15) })
end

--- `:Fence run` entry point.
---
--- The output belongs to the window and the buffer it was asked in. When the
--- program ends after the user went on to another one or began to type, the split opens below the
--- window of the block and does not take the focus.
---@param _argv string[] Unused; `:Fence run` takes no arguments.
function M.run(_argv)
  if not vim.system then
    util.notify('`:Fence run` needs Neovim 0.10+ (vim.system)', vim.log.levels.WARN)
    return
  end
  local win = api.nvim_get_current_win()
  local buf, block = util.current_block()
  if not block then
    util.notify('no fenced block under the cursor', vim.log.levels.WARN)
    return
  end
  local lang = (block.lang or ''):lower()
  local user = (require('color_my_ascii.config').get().fence_run or {}).runners or {}
  local runner = user[lang] or RUNNERS[lang]
  if not runner then
    util.notify("no runner configured for '" .. lang .. "' (see config.fence_run.runners)", vim.log.levels.WARN)
    return
  end

  local content = util.code(buf, block)
  local tmp = vim.fn.tempname() .. '.' .. util.ext_for(lang)
  vim.fn.writefile(content, tmp)

  -- Bound to a local first: `type(runner) == 'table'` narrows the local, not
  -- the second read of the field in the `or` branch.
  local declared = runner
  local cmd = type(declared) == 'table' and vim.deepcopy(declared) or vim.split(declared --[[@as string]], '%s+')
  cmd[#cmd + 1] = tmp

  util.notify('running ' .. lang .. ' …')
  local started = util.spawn(cmd, { text = true, cwd = util.cwd_for(buf) }, function(res)
    vim.schedule(function()
      pcall(vim.fn.delete, tmp)
      show_output(win, buf, lang, res)
    end)
  end)
  if not started then
    pcall(vim.fn.delete, tmp)
  end
end

return M
