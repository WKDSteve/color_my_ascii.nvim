-- TESTS/comment_ascii_spec.lua — comment_ascii.find_blocks() + parser dispatch.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local comment_ascii = require('color_my_ascii.comment_ascii')

  --- Scratch buffer with an explicit commentstring, bypassing real ftplugins.
  ---@param lines string[]
  ---@param cs string
  ---@return integer bufnr
  local function buf_with_cs(lines, cs)
    local buf = H.scratch(nil, lines)
    vim.bo[buf].commentstring = cs
    return buf
  end

  -- ---- basic block: found, content stripped of the comment prefix ----------
  do
    local buf = buf_with_cs({
      'local function foo()',
      '  -- ascii',
      '  -- +---+',
      '  -- | x |',
      '  -- +---+',
      '  -- /ascii',
      '  return 1',
      'end',
    }, '-- %s')

    local blocks = comment_ascii.find_blocks(buf)
    eq(#blocks, 1, 'one block found')
    local b = blocks[1]
    eq(b.start_line, 1, 'start_line is the marker row (0-indexed)')
    eq(b.end_line, 5, 'end_line is the /ascii row (0-indexed)')
    eq(#b.lines, 3, 'three content lines')
    eq(b.lines[1], '+---+', 'content line 1 stripped of comment prefix')
    eq(b.lines[2], '| x |', 'content line 2 stripped of comment prefix')
    eq(b.lines[3], '+---+', 'content line 3 stripped of comment prefix')
    eq(b.fence_line, 'ascii', 'fence_line carries the trimmed marker text')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- ascii-<lang> marker: forwarded verbatim for language detection -----
  do
    local buf = buf_with_cs({
      '-- ascii-python',
      '-- def f(): pass',
      '-- /ascii',
    }, '-- %s')
    local blocks = comment_ascii.find_blocks(buf)
    eq(#blocks, 1, 'ascii-lang: one block found')
    eq(blocks[1].fence_line, 'ascii-python', 'ascii-lang: fence_line keeps the language suffix')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- unclosed block: not returned (no crash) ------------------------------
  do
    local buf = buf_with_cs({
      '-- ascii',
      '-- +---+',
      'local x = 1', -- non-comment line ends the scan without a close marker
    }, '-- %s')
    local blocks = comment_ascii.find_blocks(buf)
    eq(#blocks, 0, 'unclosed block: nothing returned')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- no commentstring: returns empty, no error ----------------------------
  do
    local buf = buf_with_cs({ '-- ascii', '-- x', '-- /ascii' }, '')
    local ok_run, blocks = pcall(comment_ascii.find_blocks, buf)
    ok(ok_run, 'empty commentstring: does not error')
    eq(#blocks, 0, 'empty commentstring: nothing detected')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- different comment syntax (# for python/bash-style) ------------------
  do
    local buf = buf_with_cs({
      '# ascii',
      '# +--+',
      '# /ascii',
    }, '# %s')
    local blocks = comment_ascii.find_blocks(buf)
    eq(#blocks, 1, 'hash comments: one block found')
    eq(blocks[1].lines[1], '+--+', 'hash comments: content stripped correctly')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- non-marker comments elsewhere are ignored ----------------------------
  do
    local buf = buf_with_cs({
      '-- just a regular comment',
      '-- ascii',
      '-- +--+',
      '-- /ascii',
      '-- another regular comment',
    }, '-- %s')
    local blocks = comment_ascii.find_blocks(buf)
    eq(#blocks, 1, 'only the marked region is detected')
    eq(blocks[1].start_line, 1, 'starts at the actual marker, not line 0')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- parser.find_ascii_blocks dispatches to comment_ascii when enabled ---
  do
    require('color_my_ascii.config').setup({
      comment_ascii = { enable = true, filetypes = { 'lua' } },
    })
    local buf = buf_with_cs({ '-- ascii', '-- +--+', '-- /ascii' }, '-- %s')
    vim.bo[buf].filetype = 'lua'
    local blocks = require('color_my_ascii.parser').find_ascii_blocks(buf)
    eq(#blocks, 1, 'dispatch: parser.find_ascii_blocks finds the comment block')
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- disabled by default: parser does not scan comments -------------------
  do
    require('color_my_ascii.config').setup({}) -- comment_ascii.enable defaults false
    local buf = buf_with_cs({ '-- ascii', '-- +--+', '-- /ascii' }, '-- %s')
    vim.bo[buf].filetype = 'lua'
    local blocks = require('color_my_ascii.parser').find_ascii_blocks(buf)
    eq(
      #blocks,
      0,
      'disabled: comment blocks not detected (falls through to markdown scanner, which finds nothing here)'
    )
    api.nvim_buf_delete(buf, { force = true })
  end

  -- ---- highlighting lands on the art, not on the comment prefix ------------
  do
    local cma = require('color_my_ascii')
    cma.setup({ comment_ascii = { enable = true, filetypes = { 'lua' } }, treesitter = { enabled = false } })
    local buf = buf_with_cs({ '  -- ascii', '  -- ┌┐', '  -- /ascii' }, '-- %s')
    vim.bo[buf].filetype = 'lua'
    vim.bo[buf].commentstring = '-- %s'
    cma.setup_buffer(buf)
    local cols = {}
    local ns = api.nvim_create_namespace('ColorMyAscii')
    for _, m in ipairs(api.nvim_buf_get_extmarks(buf, ns, { 1, 0 }, { 1, -1 }, { details = true })) do
      cols[#cols + 1] = { m[3], m[4].end_col }
    end
    eq(vim.inspect(cols), vim.inspect({ { 5, 8 }, { 8, 11 } }), 'the marks cover the two corners')
    api.nvim_buf_delete(buf, { force = true })
  end

  require('color_my_ascii.config').setup({})

  -- ---- a sentence is no marker, and a new filetype means new blocks ----------
  do
    local cma = require('color_my_ascii')
    cma.setup({ comment_ascii = { enable = true, filetypes = { 'lua' } } })
    local art = H.scratch('lua', {
      '-- ascii art of the box below',
      '-- ascii',
      '-- +--+',
      '-- /ascii',
      '',
      '```ascii',
      '+==+',
      '```',
    })
    vim.bo[art].commentstring = '-- %s'
    local found = require('color_my_ascii.comment_ascii').find_blocks(art)
    H.eq(#found, 1, 'one block')
    H.eq(found[1].start_line, 1, 'it starts at the marker, not at the sentence before it')
    for _, marker in ipairs({ 'ascii-lua', 'ascii:c', 'ascii python', 'ascii - c++' }) do
      vim.api.nvim_buf_set_lines(art, 1, 2, false, { '-- ' .. marker })
      H.eq(#require('color_my_ascii.comment_ascii').find_blocks(art), 1, marker .. ' is a marker')
    end

    cma.setup_buffer(art)
    local function rows()
      local set = {}
      for _, m in ipairs(H.marks(art, 'ColorMyAscii')) do
        set[m.row] = true
      end
      return set
    end
    H.ok(rows()[2] and not rows()[6], 'as lua the block in the comment is painted')
    vim.bo[art].filetype = 'markdown'
    cma.setup_buffer(art)
    H.ok(rows()[6], 'as markdown the fenced one is, although the text is the same')
    vim.api.nvim_buf_delete(art, { force = true })
    cma.setup({})
  end
end
