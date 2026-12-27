---@module 'color_my_ascii.commands.fence.export'
--- Extracts the fenced block under the cursor into a standalone file via
--- `:Fence export ["path"] [--open] [--replace] [--html]`.
--- Resolves the block at the cursor via the public fence API, writes its content
--- to `path` (prompted with file completion when omitted), and optionally opens
--- the new file (`--open`) and/or replaces the block with a link reference in a
--- "literate tangle" style (`--replace`). Behaviour defaults come from
--- `config.fence_export`; the flags override them per call.
--- `--html` exports the block's *applied* color_my_ascii highlighting instead
--- of plain text (`<span>` runs + a stylesheet, via `highlight_export.to_html`).

local M = {}

local api = vim.api
local util = require('color_my_ascii.commands.fence.util')
local fence_path = require('color_my_ascii.commands.fence.path')

local function cfg()
  return require('color_my_ascii.config').get().fence_export or {}
end

--- Suggested default export path for the block.
---@internal
---@param bufnr integer
---@param block table
---@param ext? string Extension override (default: derived from the block's language)
---@return string
local function suggest_path(bufnr, block, ext)
  local c = cfg()
  local bufname = api.nvim_buf_get_name(bufnr)
  local dir
  if c.default_dir == 'cwd' or bufname == '' then
    dir = vim.fn.getcwd()
  else
    dir = vim.fn.fnamemodify(bufname, ':h')
  end
  local stem = (bufname ~= '' and vim.fn.fnamemodify(bufname, ':t:r')) or 'fence'
  return dir .. '/' .. stem .. '_fence.' .. (ext or util.ext_for(block.lang))
end

--- Best-effort path relative to `base` (falls back to absolute).
---@internal
---@param target string
---@param base string
---@return string
local function relpath(target, base)
  target = vim.fn.fnamemodify(target, ':p'):gsub('\\', '/')
  base = vim.fn.fnamemodify(base, ':p'):gsub('\\', '/'):gsub('/$', '')
  if target:sub(1, #base + 1) == base .. '/' then
    return './' .. target:sub(#base + 2)
  end
  -- The same directory by another name: Neovim resolves links in the name of a buffer, not in a typed path.
  local dir, name = target:match('^(.*)/([^/]*)$')
  local real_dir, real_base = vim.uv.fs_realpath(dir or ''), vim.uv.fs_realpath(base)
  if real_dir and real_base then
    real_dir, real_base = real_dir:gsub('\\', '/') .. '/', real_base:gsub('\\', '/'):gsub('/$', '') .. '/'
    if real_dir:sub(1, #real_base) == real_base then
      return './' .. real_dir:sub(#real_base + 1) .. name
    end
  end
  return target
end

--- Replace the fenced block with a link reference to the exported file.
---@internal
---@param bufnr integer
---@param block table
---@param path string
local function replace_block_with_ref(bufnr, block, path)
  local bufname = api.nvim_buf_get_name(bufnr)
  local base = bufname ~= '' and vim.fn.fnamemodify(bufname, ':h') or vim.fn.getcwd()
  local name = vim.fn.fnamemodify(path, ':t')
  local rel = relpath(path, base)
  local fmt = cfg().replace_format or '[%s](%s)'
  -- A link target ends at the first blank or unbalanced parenthesis unless it stands in <>.
  if fmt:find('](%s)', 1, true) and rel:find('[%s()]') then
    rel = '<' .. rel .. '>'
  end
  local done, ref = pcall(string.format, fmt, name, rel)
  if not done then
    util.notify('fence_export.replace_format: ' .. ref .. ' (the block was not replaced)', vim.log.levels.ERROR)
    return
  end
  -- What stands before the fence is not part of the block: the list marker, the quote, the indent.
  local open_line = api.nvim_buf_get_lines(bufnr, block.open_row, block.open_row + 1, false)[1] or ''
  local lead = open_line:match('^(.-)```') or open_line:match('^(.-)~~~') or ''
  local lines = util.with_prefix(vim.split(ref, '\n', { plain = true }), util.prefix(bufnr, block))
  lines[1] = lead .. lines[1]:sub(#lead + 1)
  api.nvim_buf_set_lines(bufnr, block.open_row, block.close_row + 1, false, lines)
end

--- Yes/No confirm through lib.nvim's shared dialog (`dialog.yesno`: "No" is first and focused, `n`/`y` are keys; a native
--- question when no float can open). `on_answer(yes)` runs once, never inside this call.
---@internal
---@param question string
---@param on_answer fun(yes: boolean)
local function confirm(question, on_answer)
  require('lib.nvim.ui.dialog').yesno(question, 'overwrite', on_answer, { kind = 'danger' })
end

--- Prompt for a path with file completion: kit.input (soft dependency: ui.nvim
--- may be missing) when ui.nvim is installed -- its
--- completion = "file" covers the cmdline-style Tab-completion this
--- needs -- else the native vim.ui.input.
---@internal
---@param prompt string
---@param default string
---@param on_input fun(path: string|nil)  # nil on cancel or an empty submit
local function prompt_path(prompt, default, on_input)
  local ok_kit, kit = pcall(require, 'ui.kit')
  if ok_kit then
    kit.input({
      prompt = prompt,
      default = default,
      completion = 'file',
      on_submit = function(path)
        on_input(vim.trim(path) ~= '' and path or nil)
      end,
      on_cancel = function()
        on_input(nil)
      end,
    })
    return
  end
  vim.ui.input({ prompt = prompt, default = default, completion = 'file' }, function(input)
    on_input((input and vim.trim(input) ~= '') and input or nil)
  end)
end

--- Commands `lib.nvim.buffer.open_literal` is asked for; any other one gets the path as its argument as it is.
local OPENS = { edit = true, split = true, vsplit = true, tabedit = true, drop = true }

--- Open `path` with the configured command, by its real name. The command may have modifiers, a size or a `!`
--- (`botright vsplit`, `15split`, `edit!`). Raises what Neovim raises.
---@internal
---@param open_cmd string
---@param path string absolute
local function open_file(open_cmd, path)
  local parsed, cmd = pcall(api.nvim_parse_cmd, open_cmd .. ' x', {})
  if not parsed or #cmd.args ~= 1 or cmd.args[1] ~= 'x' or cmd.nextcmd ~= '' then
    -- Not a command and its modifiers alone, `vsplit +5` for one: only the whole line says what it does.
    -- Windows does not read a name that begins with ` & ( ) ; ^ behind a backslash separator: `/` there.
    if fence_path.is_windows() then
      path = path:gsub('\\', '/')
    end
    vim.cmd(open_cmd .. ' ' .. vim.fn.fnameescape(path))
  elseif OPENS[cmd.cmd] and not cmd.range and not cmd.count then
    require('lib.nvim.buffer.open_literal')(path, { cmd = cmd.cmd, bang = cmd.bang, mods = cmd.mods })
  else
    cmd.args = { path }
    cmd.magic = { file = false, bar = false }
    api.nvim_cmd(cmd, {})
  end
end

--- Actually write `content` to `path` (overwrite already confirmed if needed).
---@internal
---@param bufnr integer
---@param block table
---@param content string[]
---@param path string
---@param flags { open?: boolean, replace?: boolean, tick: integer }
local function write_content(bufnr, block, content, path, flags)
  -- lib.nvim is a required dependency (see the module requires at the top of
  -- this file and docs/requirements.md) -- no fallback here, matching that.
  local text = table.concat(content, '\n')
  local ok, err
  local stat = vim.uv.fs_stat(path)
  if stat and stat.type == 'file' and stat.nlink < 2 and vim.fn.filewritable(path) == 1 then
    -- An existing file is replaced in one step: a full disk or a crash leaves the old one, not a cut one. A
    -- write-protected file goes the other way and is refused there, and one with several names keeps them.
    local ended = (text == '' or text:sub(-1) == '\n') and text or text .. '\n'
    ok, err = require('lib.nvim.fs.write.atomic')(path, ended)
  end
  -- Windows does not let go of a file another program holds open, but it can be written.
  if not ok and (not err or vim.startswith(err, 'rename failed')) then
    -- mkdir -p, a trailing newline if there is none
    ok, err = require('lib.nvim.fs.write.to_file')(path, text)
  end
  if not ok then
    util.notify('export: failed to write ' .. path .. (err and (': ' .. err) or ''), vim.log.levels.ERROR)
    return
  end
  util.notify(('exported %d line(s) to %s'):format(#content, vim.fn.fnamemodify(path, ':~:.')))

  local c = cfg()
  if flags.replace or c.replace then
    -- The path or the overwrite question may be answered much later. A buffer that changed meanwhile has moved the
    -- block, and other lines would be swapped for the link: the file is written, the block stays.
    if not api.nvim_buf_is_loaded(bufnr) or api.nvim_buf_get_changedtick(bufnr) ~= flags.tick then
      util.notify('the buffer changed while the question was open: the block was not replaced', vim.log.levels.WARN)
    elseif util.modifiable(bufnr) then
      replace_block_with_ref(bufnr, block, path)
    end
  end
  if flags.open or c.open_after then
    pcall(open_file, c.open_cmd or 'vsplit', path)
  end
end

--- Normalize a user- or prompt-supplied export path.
---@param path string
---@return string
local function resolve_target_path(path)
  path = fence_path.expand(path)
  return vim.fn.fnamemodify(path, ':p')
end

--- Write `content` to an already-resolved `path`, confirming overwrite first.
---@internal
---@param bufnr integer
---@param block table
---@param content string[]
---@param path string
---@param flags { open?: boolean, replace?: boolean, tick: integer }
local function write_with_confirm(bufnr, block, content, path, flags)
  local function do_write()
    write_content(bufnr, block, content, path, flags)
  end

  if vim.fn.filereadable(path) == 1 then
    confirm(("'%s' exists. Overwrite?"):format(vim.fn.fnamemodify(path, ':~')), function(yes)
      if not yes then
        util.notify('export cancelled')
        return
      end
      do_write()
    end)
    return
  end

  do_write()
end

--- `:Fence export` entry point.
---@param argv string[] Tokens after `export` (path + flags, in any order).
function M.run(argv)
  local flags = { open = false, replace = false, html = false }
  local path = nil
  for _, a in ipairs(argv or {}) do
    if a == '--open' then
      flags.open = true
    elseif a == '--replace' then
      flags.replace = true
    elseif a == '--html' then
      flags.html = true
    elseif a:sub(1, 2) == '--' then
      util.notify('export: unknown flag ' .. a, vim.log.levels.WARN)
    elseif not path then
      path = a
    end
  end

  local bufnr = api.nvim_get_current_buf()
  flags.tick = api.nvim_buf_get_changedtick(bufnr)
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local block = require('color_my_ascii.api.fences').block_at(bufnr, row, { include_fence = true })
  if not block then
    util.notify('no fenced block under the cursor', vim.log.levels.WARN)
    return
  end

  local content
  if flags.html then
    util.repaint(bufnr)
    local html = require('color_my_ascii.highlight_export').to_html(bufnr, block)
    content = vim.split(html, '\n', { plain = true })
  else
    content = util.code(bufnr, block)
  end

  if path then
    write_with_confirm(bufnr, block, content, resolve_target_path(path), flags)
    return
  end

  -- No path given: prompt with the suggested default + file completion.
  local suggested = suggest_path(bufnr, block, flags.html and 'html' or nil)
  prompt_path('Export fence to: ', suggested, function(chosen_path)
    if not chosen_path then
      util.notify('export cancelled')
      return
    end
    write_with_confirm(bufnr, block, content, resolve_target_path(chosen_path), flags)
  end)
end

return M
