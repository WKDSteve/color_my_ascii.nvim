---@module 'color_my_ascii.commands.fence.open'
--- Edits a fenced block in a real split buffer via `:Fence open [--split|--vsplit|--tab|--edit]`,
--- with the correct filetype so LSP/formatter tooling attaches, syncing changes back on `:w`.
--- A lightweight "otter-lite": instead of proxying LSP into the markdown buffer,
--- it opens the fence content as a temp file with the right extension, so the
--- language's LSP and tooling attach normally. The fence interior is anchored
--- with extmarks in the source buffer, so edits above the block don't break the
--- write-back mapping. The temp file is removed when its buffer is wiped.

local M = {}

local api = vim.api
local util = require('color_my_ascii.commands.fence.util')
local autocmd = require('lib.nvim.bindings.autocmd')

--- Extmark namespace for the source-buffer region anchors.
local ns = api.nvim_create_namespace('ColorMyAsciiFenceOpen')

--- Active edit sessions, keyed by the temp buffer number. `synced` is the block
--- in the source as this session last read or wrote it. `group`/`ids` are the
--- session's augroup and the id of every autocmd made through the wrapper, so
--- `cleanup` can take back their records too.
---@type table<integer, { src: integer, start_id: integer, end_id: integer, tmpfile: string, prefix: string, synced: string[], group?: integer, ids?: integer[] }>
local sessions = {}

--- Whether `row` of `buf` still holds a fence delimiter (behind a quote or list marker, too).
---@internal
---@param buf integer
---@param row integer 0-indexed
---@return boolean
local function is_fence(buf, row)
  local line = row >= 0 and api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
  return line:find('```', 1, true) ~= nil or line:find('~~~', 1, true) ~= nil
end

--- Where the text of `tbuf` goes in the source buffer, or nil and a message if
--- it cannot go there. A block that was changed in the source since the last sync
--- is only given out with `force`.
---@internal
---@param tbuf integer
---@param force? boolean
---@return integer|nil srow First row of the block's interior
---@return integer|nil erow Row of its closing fence
local function target(tbuf, force)
  local s = sessions[tbuf]
  if not api.nvim_buf_is_loaded(s.src) then
    util.notify('not written back: the buffer of the block is closed', vim.log.levels.WARN)
    return nil
  end
  local sp = api.nvim_buf_get_extmark_by_id(s.src, ns, s.start_id, {})
  local ep = api.nvim_buf_get_extmark_by_id(s.src, ns, s.end_id, {})
  local srow, erow = sp[1], ep[1]
  if not (srow and erow and erow >= srow and is_fence(s.src, srow - 1) and is_fence(s.src, erow)) then
    -- The block was removed meanwhile: its place now holds other text.
    util.notify('not written back: the block is no longer there', vim.log.levels.WARN)
    return nil
  end
  if not util.modifiable(s.src) then
    return nil
  end
  -- The text, not the place: lines added above the block only move it.
  if not force and not vim.deep_equal(api.nvim_buf_get_lines(s.src, srow, erow, false), s.synced) then
    util.notify('not written back: the block was changed in the source buffer (:w! overwrites it)', vim.log.levels.WARN)
    return nil
  end
  return srow, erow
end

--- Sync the temp buffer's content back into the source fence.
---@param tbuf integer
---@param force? boolean Overwrite a block that was changed in the source, too
---@return boolean written
function M.sync(tbuf, force)
  local s = sessions[tbuf]
  if not s then
    return false
  end
  local srow, erow = target(tbuf, force)
  if not (srow and erow) then
    return false
  end
  local new_lines = api.nvim_buf_get_lines(tbuf, 0, -1, false)
  util.set_code(s.src, srow, erow, new_lines, s.prefix)
  -- Read back up to the end mark: longer fences around the block do not count.
  local ep = api.nvim_buf_get_extmark_by_id(s.src, ns, s.end_id, {})
  s.synced = api.nvim_buf_get_lines(s.src, srow, ep[1], false)
  return true
end

--- Whether the running write is one of the split's own file, not a copy (`:w other.txt`).
---@internal
---@param tbuf integer
---@return boolean
local function own_file(tbuf)
  -- Neovim may have resolved a link in only one of the two: the temp directory of macOS is behind one.
  local function real(path)
    return vim.fs.normalize(vim.uv.fs_realpath(path) or path, { expand_env = false })
  end
  return real(vim.fn.expand('<amatch>')) == real(api.nvim_buf_get_name(tbuf))
end

--- Whether the running `:w` of `tbuf` may go on (asked in `BufWritePre`). A copy may always be written: it is
--- the way out when the block is gone.
---@internal
---@param tbuf integer
---@return boolean
function M.may_write(tbuf)
  return sessions[tbuf] == nil or not own_file(tbuf) or target(tbuf, vim.v.cmdbang == 1) ~= nil
end

--- Tear down a session: delete the temp file and the region anchors, and take
--- back the session's autocmds, their records and the group.
---
--- `autocmd.delete(id)` for each autocmd rather than only deleting the group: the
--- records in `lib.nvim.bindings.autocmd` survive a deleted group, and are only
--- dropped through `delete(id)` or by asking for the same group again -- whose
--- name here carries the temp buffer number, which is never asked for twice. So
--- every `:Fence open` used to leave two records (and an empty group) behind.
---@param tbuf integer
function M.cleanup(tbuf)
  local s = sessions[tbuf]
  if not s then
    return
  end
  for _, id in ipairs(s.ids or {}) do
    pcall(autocmd.delete, id)
  end
  if s.group then
    pcall(api.nvim_del_augroup_by_id, s.group)
  end
  pcall(vim.fn.delete, s.tmpfile)
  if api.nvim_buf_is_valid(s.src) then
    pcall(api.nvim_buf_del_extmark, s.src, ns, s.start_id)
    pcall(api.nvim_buf_del_extmark, s.src, ns, s.end_id)
  end
  sessions[tbuf] = nil
end

--- `:Fence open` entry point.
---@param argv string[] Tokens after `open` (`--split`, `--vsplit`, `--tab`, `--edit`).
function M.run(argv)
  local buf, block = util.current_block()
  if not block then
    util.notify('no fenced block under the cursor', vim.log.levels.WARN)
    return
  end

  local open_cmd = 'vsplit'
  for _, a in ipairs(argv or {}) do
    if a == '--split' then
      open_cmd = 'split'
    elseif a == '--vsplit' then
      open_cmd = 'vsplit'
    elseif a == '--tab' then
      open_cmd = 'tabedit'
    elseif a == '--edit' then
      open_cmd = 'edit'
    end
  end

  local content, prefix = util.code(buf, block)
  local lang = block.lang or ''

  -- Anchor the interior [content_start, content_end) in the source buffer. The
  -- start mark has left gravity: with the default one, replacing the interior
  -- moves it behind the new lines, and the next `:w` would append instead of
  -- replacing.
  local start_id = api.nvim_buf_set_extmark(buf, ns, block.content_start, 0, { right_gravity = false })
  local end_id = api.nvim_buf_set_extmark(buf, ns, block.content_end, 0, {})

  -- Temp file with the language's extension so LSP/tooling attach.
  local tmp = vim.fn.tempname() .. '.' .. util.ext_for(lang)
  vim.fn.writefile(content, tmp)

  require('lib.nvim.buffer.open_literal')(tmp, { cmd = open_cmd })
  local tbuf = api.nvim_get_current_buf()
  if lang ~= '' then
    pcall(function()
      vim.bo[tbuf].filetype = util.filetype_for(lang)
    end)
  end

  sessions[tbuf] = {
    src = buf,
    start_id = start_id,
    end_id = end_id,
    tmpfile = tmp,
    prefix = prefix,
    synced = util.content(buf, block),
  }

  -- `group()` rather than `augroup.create.clear()`: clearing through the
  -- module drops the previous session's records along with its autocmds, so
  -- re-opening a fence in the same scratch buffer cannot leave a stale row in
  -- the generated bindings table.
  local grp = autocmd.group('ColorMyAsciiFenceOpen_' .. tbuf, true)
  local ids = {}
  sessions[tbuf].group = grp
  sessions[tbuf].ids = ids
  -- Text that cannot go into the block must not count as saved, or `:wq` would drop it. Only a `:throw` stops
  -- the write: an error in a Lua callback does not, and 'modified' set in BufWritePost is taken back by Neovim.
  -- Hence no callback, and not the wrapper, which takes nothing else.
  api.nvim_create_autocmd('BufWritePre', {
    group = grp,
    buffer = tbuf,
    command = ('if !luaeval(\'require("color_my_ascii.commands.fence.open").may_write(_A)\', %d)'):format(tbuf)
      .. " | throw 'color_my_ascii: not saved' | endif",
    desc = '[color_my_ascii] Keep an edit that cannot go back into its block',
  })
  ids[#ids + 1] = autocmd.create('BufWritePost', function()
    -- The bang of `:w! other.txt` is about that file, not about the block.
    local own = own_file(tbuf)
    if not M.sync(tbuf, vim.v.cmdbang == 1 and own) and own then
      -- Only reached with `:silent! w`, which drops the `:throw` above, too.
      vim.schedule(function()
        if api.nvim_buf_is_valid(tbuf) then
          vim.bo[tbuf].modified = true
        end
      end)
    end
  end, {
    group = grp,
    buffer = tbuf,
    desc = '[color_my_ascii] Sync fence edit back to the source buffer',
  })
  -- Not BufUnload: `:e` and `:e!` unload the buffer too, before they read the file again.
  ids[#ids + 1] = autocmd.create({ 'BufWipeout', 'BufDelete' }, function()
    M.cleanup(tbuf)
  end, {
    group = grp,
    buffer = tbuf,
    once = true,
    desc = '[color_my_ascii] Clean up fence edit session',
  })

  util.notify('editing fence in split — :w syncs back to the block')
end

return M
