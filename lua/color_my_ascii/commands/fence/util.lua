---@module 'color_my_ascii.commands.fence.util'
--- Shared helpers for the `:Fence` subcommands.

local M = {}

local api = vim.api
local notify = require('lib.nvim.notify').create('[color_my_ascii.fence]')

--- The fenced block under the cursor (interior + fence lines count as "under").
---@param opts? table Extra opts forwarded to fences.block_at
---@return integer bufnr
---@return table|nil block
function M.current_block(opts)
  local buf = api.nvim_get_current_buf()
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local o = vim.tbl_extend('keep', opts or {}, { include_fence = true })
  local block = require('color_my_ascii.api.fences').block_at(buf, row, o)
  return buf, block
end

--- Interior content lines of a block.
---@param bufnr integer
---@param block table
---@return string[]
function M.content(bufnr, block)
  return api.nvim_buf_get_lines(bufnr, block.content_start, block.content_end, false)
end

--- What stands before the code on every line of a block inside a list item or a
--- quote: the text before the opening fence, a list marker as blanks.
---@param bufnr integer
---@param block table
---@return string
function M.prefix(bufnr, block)
  local line = api.nvim_buf_get_lines(bufnr, block.open_row, block.open_row + 1, false)[1] or ''
  local lead = line:match('^[^`~]*')
  return (lead:gsub('[^%s>]', ' '))
end

--- `line` without `prefix`, or without as much of it as the line has.
---@internal
---@param line string
---@param prefix string
---@return string
local function strip(line, prefix)
  if line:sub(1, #prefix) == prefix then
    return line:sub(#prefix + 1)
  end
  local pos = 1
  for i = 1, #prefix do
    if prefix:sub(i, i) == '>' then
      local _, stop = line:find('^%s*>', pos)
      if not stop then
        break
      end
      pos = stop + 1
    elseif line:find('^[ \t]', pos) then
      pos = pos + 1
    end
  end
  return line:sub(pos)
end

--- The code of a block: its content lines without the indent or quote marker of
--- the list item or quote the block is in, which is no part of the code.
---@param bufnr integer
---@param block table
---@return string[] lines
---@return string prefix What `with_prefix` puts back
function M.code(bufnr, block)
  local lines, prefix = M.content(bufnr, block), M.prefix(bufnr, block)
  if prefix ~= '' then
    for i, line in ipairs(lines) do
      lines[i] = strip(line, prefix)
    end
  end
  return lines, prefix
end

--- The inverse of `code`: `lines` as they stand in the buffer.
---@param lines string[]
---@param prefix string
---@return string[]
function M.with_prefix(lines, prefix)
  if prefix == '' then
    return lines
  end
  local bare = prefix:gsub('%s+$', '')
  local out = {}
  for i, line in ipairs(lines) do
    out[i] = line == '' and bare or prefix .. line
  end
  return out
end

--- Length of the longest run of `char` that starts one of `lines` (0 if none has
--- three or more): such a line closes a fence that is not longer.
---@param lines string[]
---@param char string '`' or '~'
---@return integer
function M.longest_fence(lines, char)
  local longest = 0
  for _, line in ipairs(lines) do
    local run = line:match('^%s*(' .. char:rep(3) .. '+)')
    longest = math.max(longest, run and #run or 0)
  end
  return longest
end

--- Replace the content rows `[first, last)` of a block by `lines`, putting
--- `prefix` in front of each. A line of the new text that would close the block
--- makes both of its fences longer.
---@param bufnr integer
---@param first integer 0-indexed, the row below the opening fence
---@param last integer 0-indexed, the row of the closing fence
---@param lines string[] Code as `code` returns it
---@param prefix string
---@return nil
function M.set_code(bufnr, first, last, lines, prefix)
  api.nvim_buf_set_lines(bufnr, first, last, false, M.with_prefix(lines, prefix))

  local open_line = api.nvim_buf_get_lines(bufnr, first - 1, first, false)[1] or ''
  local char = open_line:match('([`~])%1%1')
  local need = char and M.longest_fence(lines, char) + 1 or 0
  if need < 4 then
    return
  end
  for _, row in ipairs({ first - 1, first + #lines }) do
    local line = api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ''
    local from, to = line:find(char:rep(3) .. '+')
    if from and to - from + 1 < need then
      -- Only the added characters: whole lines would move the anchors of `:Fence open`.
      to = to --[[@as integer]] -- `find` gives both ends or neither
      api.nvim_buf_set_text(bufnr, row, to, row, to, { char:rep(need - (to - from + 1)) })
    end
  end
end

--- Prefixed notify.
---@param msg string
---@param level? integer
function M.notify(msg, level)
  notify.notify(msg, level or vim.log.levels.INFO)
end

--- Whether the text of `bufnr` can be changed; a message if not.
---@param bufnr integer
---@return boolean
function M.modifiable(bufnr)
  if vim.bo[bufnr].modifiable then
    return true
  end
  M.notify("the buffer is not modifiable ('nomodifiable')", vim.log.levels.WARN)
  return false
end

--- Paint `bufnr` now. The highlighting follows a change of the text only after a
--- delay, and what reads it back must not get the colors of the old text.
---@param bufnr integer
---@return nil
function M.repaint(bufnr)
  require('color_my_ascii').highlight_buffer(bufnr)
end

--- Explicit `cwd` for a child process spawned on behalf of a buffer (SEC-02:
--- never let a subprocess implicitly inherit whatever the global editor cwd
--- happens to be — resolve it from the buffer being acted on instead, so a
--- stray `:cd` in an unrelated window can't redirect where `:Fence run`/
--- `:Fence format` execute). Falls back to the editor cwd, captured explicitly
--- at call time, for unnamed buffers and for names without a directory on disk
--- (`oil://...`, a file in a folder that does not exist yet).
---@param bufnr integer
---@return string
function M.cwd_for(bufnr)
  local name = api.nvim_buf_get_name(bufnr)
  local dir = name ~= '' and vim.fn.fnamemodify(name, ':p:h') or ''
  if dir ~= '' and vim.fn.isdirectory(dir) == 1 then
    return dir
  end
  return vim.fn.getcwd()
end

--- Start `cmd` without a shell. `vim.system` raises when the program cannot be
--- started (not installed); that becomes a message instead of a stack trace.
---@param cmd string[]
---@param opts vim.SystemOpts
---@param on_exit fun(res: vim.SystemCompleted)
---@return boolean started
function M.spawn(cmd, opts, on_exit)
  -- lib.nvim's start names a missing program in its error, not the unreachable path that stands for it in the argv
  local has_start, start = pcall(require, 'lib.nvim.cross.executable.start')
  local system = has_start and start.system or vim.system
  local ok, err = pcall(system, require('color_my_ascii.util.start_argv')(cmd), opts, on_exit)
  if not ok then
    M.notify(('cannot start %s: %s'):format(tostring(cmd[1]), tostring(err)), vim.log.levels.ERROR)
  end
  return ok
end

--- The exit code of a finished `vim.system` process. libuv reports a process that
--- a signal ended (the OOM killer, a crash) as code 0 plus the signal; its output
--- is cut short, so that is 128 + signal here, as in a shell.
---@param res vim.SystemCompleted
---@return integer
function M.exit_code(res)
  local code, signal = res.code or 0, res.signal or 0
  return code == 0 and signal ~= 0 and 128 + signal or code
end

--- Fence-language tag -> file extension. Shared by export/open/run.
---@type table<string, string>
local EXT = {
  javascript = 'js',
  js = 'js',
  jsx = 'jsx',
  node = 'js',
  typescript = 'ts',
  ts = 'ts',
  tsx = 'tsx',
  python = 'py',
  py = 'py',
  lua = 'lua',
  c = 'c',
  cpp = 'cpp',
  ['c++'] = 'cpp',
  cxx = 'cpp',
  cc = 'cpp',
  csharp = 'cs',
  cs = 'cs',
  ['c#'] = 'cs',
  java = 'java',
  kotlin = 'kt',
  kt = 'kt',
  scala = 'scala',
  groovy = 'groovy',
  go = 'go',
  golang = 'go',
  rust = 'rs',
  rs = 'rs',
  zig = 'zig',
  ruby = 'rb',
  rb = 'rb',
  php = 'php',
  perl = 'pl',
  pl = 'pl',
  bash = 'sh',
  sh = 'sh',
  shell = 'sh',
  zsh = 'sh',
  fish = 'fish',
  powershell = 'ps1',
  ps1 = 'ps1',
  html = 'html',
  css = 'css',
  scss = 'scss',
  sass = 'sass',
  less = 'less',
  json = 'json',
  jsonc = 'jsonc',
  yaml = 'yaml',
  yml = 'yaml',
  toml = 'toml',
  xml = 'xml',
  sql = 'sql',
  graphql = 'graphql',
  proto = 'proto',
  markdown = 'md',
  md = 'md',
  mdx = 'mdx',
  tex = 'tex',
  rst = 'rst',
  vim = 'vim',
  viml = 'vim',
  vimscript = 'vim',
  haskell = 'hs',
  hs = 'hs',
  elixir = 'ex',
  ex = 'ex',
  erlang = 'erl',
  clojure = 'clj',
  clj = 'clj',
  elm = 'elm',
  ocaml = 'ml',
  fsharp = 'fs',
  swift = 'swift',
  dart = 'dart',
  r = 'r',
  julia = 'jl',
  jl = 'jl',
  dockerfile = 'dockerfile',
  docker = 'dockerfile',
  make = 'mk',
  makefile = 'mk',
  cmake = 'cmake',
  mermaid = 'mmd',
  dot = 'dot',
  graphviz = 'dot',
  nix = 'nix',
}

--- File extension for a fence language tag (honours fence_export.ext_map).
---@param lang string|nil
---@return string
function M.ext_for(lang)
  local key = type(lang) == 'string' and vim.trim(lang):lower() or ''
  local user = (require('color_my_ascii.config').get().fence_export or {}).ext_map or {}
  return user[key] or EXT[key] or 'txt'
end

--- Fence-language tag -> Vim filetype (for open/run window filetype). Falls back
--- to the tag itself, which already matches many filetypes.
---@type table<string, string>
local FT = {
  js = 'javascript',
  node = 'javascript',
  jsx = 'javascriptreact',
  ts = 'typescript',
  tsx = 'typescriptreact',
  py = 'python',
  rb = 'ruby',
  sh = 'sh',
  bash = 'sh',
  shell = 'sh',
  zsh = 'sh',
  ['c++'] = 'cpp',
  cxx = 'cpp',
  cc = 'cpp',
  cs = 'cs',
  csharp = 'cs',
  kt = 'kotlin',
  golang = 'go',
  rs = 'rust',
  pl = 'perl',
  viml = 'vim',
  vimscript = 'vim',
  hs = 'haskell',
  ex = 'elixir',
  clj = 'clojure',
  ps1 = 'ps1',
  powershell = 'ps1',
  md = 'markdown',
  yml = 'yaml',
  golang_ = 'go',
}
--- @param lang string|nil
--- @return string
function M.filetype_for(lang)
  local key = type(lang) == 'string' and vim.trim(lang):lower() or ''
  return FT[key] or key
end

--- Known fence language tags (for `lang`/`wrap` completion).
---@return string[]
function M.lang_tags()
  local set = {}
  local map = require('color_my_ascii.config').get().fence_language_map or {}
  for k in pairs(map) do
    set[k] = true
  end
  for k in pairs(EXT) do
    set[k] = true
  end
  local out = {}
  for k in pairs(set) do
    out[#out + 1] = k
  end
  table.sort(out)
  return out
end

return M
