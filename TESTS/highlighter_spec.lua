-- TESTS/highlighter_spec.lua — the four heuristic passes and the treesitter
-- addition on top of them.
--
-- `byte_offsets_spec.lua` pins where the extmarks land; this file pins which
-- ones exist at all: the feature flags that switch a pass off, the precedence
-- between passes, the whole-word rule, and the way a rejected extmark is
-- reported (or deliberately not) rather than raised.

return function(H)
  local eq, ok = H.eq, H.ok
  local config = require('color_my_ascii.config')
  local parser = require('color_my_ascii.parser')
  local highlighter = require('color_my_ascii.highlighter')

  local NS = 'ColorMyAscii'

  ---@param lines string[]
  ---@return { row: integer, col: integer, end_col: integer|nil, hl: string|nil }[] marks
  ---@return integer bufnr
  local function paint(lines)
    local buf = H.scratch('markdown', lines)
    highlighter.clear_buffer(buf)
    for _, block in ipairs(parser.find_ascii_blocks(buf)) do
      highlighter.highlight_block(buf, block)
    end
    return H.marks(buf, NS), buf
  end

  ---@param marks { hl: string|nil }[]
  ---@param hl string
  ---@return integer
  local function count_hl(marks, hl)
    local n = 0
    for _, m in ipairs(marks) do
      if m.hl == hl then
        n = n + 1
      end
    end
    return n
  end

  local NO_TS = { enabled = false, block_detection = false, syntax_highlight = false }

  -- ----------------------------------------------------------- clear_buffer

  config.setup({ default_text_hl = 'Comment', treesitter = NO_TS })
  local marks, buf = paint({ '```ascii', 'abc', '```' })
  ok(#marks > 0, 'a block produces extmarks')
  highlighter.clear_buffer(buf)
  eq(#H.marks(buf, NS), 0, 'clear_buffer removes every mark in the namespace')
  -- Idempotent, and harmless on a buffer it never touched.
  highlighter.clear_buffer(buf)
  eq(#H.marks(buf, NS), 0, 'clearing twice is a no-op')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- --------------------------------------------------- pass 1: default text

  config.setup({ default_text_hl = nil, treesitter = NO_TS })
  marks, buf = paint({ '```ascii', 'abc', '```' })
  eq(count_hl(marks, 'Comment'), 0, 'no default_text_hl means no whole-line mark')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- A custom highlight table is resolved to a generated group name once, at
  -- setup time -- the highlighter only ever sees a string.
  config.setup({ default_text_hl = { fg = '#ff0000', bold = true }, treesitter = NO_TS })
  eq(type(config.get().default_text_hl), 'string', 'a table default_text_hl is resolved to a group name')
  marks, buf = paint({ '```ascii', 'abc', '```' })
  ok(H.has_mark(marks, 1, 0, 3, config.get().default_text_hl), 'and that group is what gets applied')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- Neovim draws marks of one start and one priority in no promised order, so the text below needs a lower priority
  -- than the character that starts the line with it.
  config.setup({ default_text_hl = 'Comment', overrides = { ['+'] = 'ErrorMsg' }, treesitter = NO_TS })
  buf = select(2, paint({ '```ascii', '+ab', '```', '`+ab`' }))
  highlighter.highlight_inline_codes(buf)
  local priority = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, vim.api.nvim_create_namespace(NS), 0, -1, { details = true })) do
    priority[m[2]] = priority[m[2]] or {}
    priority[m[2]][m[4].hl_group] = m[4].priority
  end
  ok(priority[1].Comment < priority[1].ErrorMsg, 'the default text lies below the characters of a block')
  ok(priority[3].Comment < priority[3].ErrorMsg, 'and of inline code')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- ------------------------------------------------------ pass 2: characters

  config.setup({
    default_text_hl = nil,
    overrides = { ['+'] = 'ErrorMsg' },
    enable_bracket_highlighting = true,
    treesitter = NO_TS,
  })
  marks, buf = paint({ '```ascii', '+(x)+', '```' })
  eq(count_hl(marks, 'ErrorMsg'), 2, 'an override applies to every occurrence of the character')
  ok(H.has_mark(marks, 1, 1, 2, 'Operator'), 'the parentheses are painted')
  vim.api.nvim_buf_delete(buf, { force = true })

  config.setup({ default_text_hl = nil, enable_bracket_highlighting = false, treesitter = NO_TS })
  marks, buf = paint({ '```ascii', '([{+}])', '```' })
  eq(count_hl(marks, 'Operator'), 1, 'with the flag off the brackets are plain, the operator between them is not')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- A bracket the user puts into a group or an override has its color there, whatever the flag says.
  for _, flag in ipairs({ true, false }) do
    config.setup({
      enable_bracket_highlighting = flag,
      groups = { operators = { chars = '+(', hl = 'Operator' }, corners = { chars = '[]', hl = 'Title' } },
      overrides = { ['}'] = 'ErrorMsg' },
      treesitter = NO_TS,
    })
    local at = 'with the flag ' .. (flag and 'on' or 'off')
    eq(config.get_char_highlight('('), 'Operator', 'a bracket in the own operators group is colored ' .. at)
    eq(config.get_char_highlight('['), 'Title', 'one in a group of its own ' .. at)
    eq(config.get_char_highlight('}'), 'ErrorMsg', 'and an override ' .. at)
    eq(config.get_char_highlight('{'), flag and 'Operator' or nil, 'the others follow the flag ' .. at)
  end

  -- Every scheme: its own flag decides, the user's goes over it, and the color is the one of its operators.
  for _, name in ipairs(require('color_my_ascii.scheme_loader').get_available_schemes()) do
    local on = require('color_my_ascii.schemes.' .. name).enable_bracket_highlighting
    config.setup({ scheme = name })
    local operator = config.get_char_highlight('+')
    ok(operator, name .. ' colors operators')
    for _, char in ipairs({ '(', ')', '[', ']', '{', '}' }) do
      config.setup({ scheme = name })
      eq(config.get_char_highlight(char), on and operator or nil, name .. ': ' .. char .. ' as its flag says')
    end
    config.setup({ scheme = name, enable_bracket_highlighting = not on })
    eq(config.get_char_highlight('('), not on and operator or nil, name .. ': the flag of the user wins')
  end

  -- With a groups table that does not contain them, the flag behaves as
  -- documented in both positions.
  local bare_groups = { operators = { chars = '+', hl = 'Operator' } }
  config.setup({
    default_text_hl = nil,
    groups = bare_groups,
    enable_bracket_highlighting = false,
    treesitter = NO_TS,
  })
  marks, buf = paint({ '```ascii', '(x)', '```' })
  eq(count_hl(marks, 'Operator'), 0, 'brackets go unpainted once no group claims them')
  vim.api.nvim_buf_delete(buf, { force = true })

  config.setup({
    default_text_hl = nil,
    groups = bare_groups,
    enable_bracket_highlighting = true,
    treesitter = NO_TS,
  })
  marks, buf = paint({ '```ascii', '(x)', '```' })
  eq(count_hl(marks, 'Operator'), 2, 'and are painted again when the flag turns them back on')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- ------------------------------------------------- pass 3: function names

  config.setup({
    default_text_hl = nil,
    enable_function_names = true,
    enable_keywords = false,
    enable_bracket_highlighting = false,
    treesitter = NO_TS,
  })
  marks, buf = paint({ '```ascii', 'zzfn(a) zzfn2 ()', '```' })
  eq(count_hl(marks, 'Function'), 2, 'a name followed by "(" is a function, whitespace allowed between')
  vim.api.nvim_buf_delete(buf, { force = true })

  config.setup({ default_text_hl = nil, enable_function_names = false, treesitter = NO_TS })
  marks, buf = paint({ '```ascii', 'zzfn(a)', '```' })
  eq(count_hl(marks, 'Function'), 0, 'the flag switches the pass off')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- A word that is a known keyword is NOT re-labelled as a function, even when
  -- a "(" follows it -- `if (x)` must stay a keyword.
  config.setup({
    default_text_hl = nil,
    enable_function_names = true,
    enable_keywords = true,
    enable_bracket_highlighting = false,
    languages = { probe = { words = { 'zzkw' }, hl = 'Keyword' } },
    treesitter = NO_TS,
  })
  marks, buf = paint({ '```ascii', 'zzkw(a)', '```' })
  eq(count_hl(marks, 'Function'), 0, 'a keyword followed by "(" is not a function name')
  eq(count_hl(marks, 'Keyword'), 1, 'it stays a keyword')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- `:=` is a keyword of Go and both of its characters have a color of their own: the keyword lies above them.
  config.setup({ treesitter = NO_TS })
  buf = select(2, paint({ '```ascii-go', 'x := 1', '```' }))
  local on_top
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, vim.api.nvim_create_namespace(NS), 0, -1, { details = true })) do
    if m[3] <= 3 and m[4].end_col > 3 and (not on_top or m[4].priority >= on_top.priority) then
      on_top = m[4]
    end
  end
  eq(on_top.end_col, 4, 'the whole := has the color of the keyword')
  eq(on_top.hl_group, config.get_keyword_languages(':=')[1].hl, 'which is the one of the language')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- `new` and `display` are keywords elsewhere (cpp, css, ...), in C they are names like any other.
  config.setup({ enable_function_names = true, treesitter = NO_TS })
  marks, buf = paint({ '```ascii-c', 'display(new(x))', '```' })
  ok(H.has_mark(marks, 1, 0, 7, 'Function'), 'a keyword of another language is a function name here')
  ok(H.has_mark(marks, 1, 8, 11, 'Function'), 'so is the second one')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- ------------------------------------------------------- pass 4: keywords

  config.setup({
    default_text_hl = nil,
    enable_keywords = false,
    languages = { probe = { words = { 'zzkw' }, hl = 'Keyword' } },
    treesitter = NO_TS,
  })
  marks, buf = paint({ '```ascii', 'zzkw', '```' })
  eq(count_hl(marks, 'Keyword'), 0, 'enable_keywords = false empties the keyword lookup entirely')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- The same word in two languages: without a detected language the first
  -- entry wins; with one, the matching language's highlight is used.
  config.setup({
    default_text_hl = nil,
    enable_function_names = false,
    enable_bracket_highlighting = false,
    enable_language_detection = true,
    language_detection_threshold = 1,
    languages = {
      zzalpha = { words = { 'zzshared' }, unique_words = { 'zzonlyalpha' }, hl = 'Keyword' },
      zzbeta = { words = { 'zzshared' }, unique_words = { 'zzonlybeta' }, hl = 'Identifier' },
    },
    treesitter = NO_TS,
  })

  marks, buf = paint({ '```ascii-zzbeta', 'zzshared', '```' })
  eq(count_hl(marks, 'Identifier'), 1, "an explicit ascii-<lang> fence picks that language's highlight")
  eq(count_hl(marks, 'Keyword'), 0, "and not the other language's")
  vim.api.nvim_buf_delete(buf, { force = true })

  -- A word appearing twice is highlighted at both positions; an occurrence
  -- embedded in a longer word is not highlighted at all (whole-word rule, both
  -- boundaries).
  marks, buf = paint({ '```ascii', 'zzshared zzshared xzzsharedx', '```' })
  local spans, total = {}, 0
  for _, m in ipairs(marks) do
    if m.hl == 'Keyword' or m.hl == 'Identifier' then
      spans[('%d-%d'):format(m.col, m.end_col)] = true
      total = total + 1
    end
  end
  ok(spans['0-8'] and spans['9-17'], 'both whole-word occurrences are highlighted')
  ok(not spans['19-27'], 'the occurrence inside xzzsharedx is not')
  eq(vim.tbl_count(spans), 2, 'and nothing else is')
  eq(total, 2, 'each of the two positions carries one mark')
  vim.api.nvim_buf_delete(buf, { force = true })

  -- -------------------------------------------------- rejected extmarks
  --
  -- `safe_api.set_extmark` validates the requested columns against the line
  -- content the caller passes. A block whose recorded content is longer than
  -- the buffer line it points at (a stale cache entry is exactly that) is
  -- therefore refused, not raised -- and reported only in debug mode.

  config.setup({ default_text_hl = 'Comment', debug_enabled = false, treesitter = NO_TS })
  local stale_buf = H.scratch('markdown', { '```ascii', 'ab', '```' })
  ---@type ColorMyAscii.Block
  local stale = { start_line = 0, end_line = 2, lines = { 'a much longer line than the buffer has' }, fence_line = '' }

  ok(pcall(highlighter.highlight_block, stale_buf, stale), 'an out-of-range range is refused, not raised')

  -- `highlighter.lua` binds `local notify = vim.notify` at load time, so a
  -- later swap of `vim.notify` would never be seen: the module has to be
  -- re-required while the capture is installed. Same seam rule as everywhere
  -- else in this suite -- replace the dependency before the require.
  local quiet = H.reload_notify({ 'color_my_ascii.highlighter' }, function(mods)
    mods['color_my_ascii.highlighter'].highlight_block(stale_buf, stale)
  end)
  eq(#quiet, 0, 'and stays quiet outside debug mode')

  config.setup({ default_text_hl = 'Comment', debug_enabled = true, treesitter = NO_TS })
  local loud = H.reload_notify({ 'color_my_ascii.highlighter' }, function(mods)
    mods['color_my_ascii.highlighter'].highlight_block(stale_buf, stale)
  end)
  ok(H.notified(loud, 'Failed to set extmark'), 'debug mode reports the refusal')
  vim.api.nvim_buf_delete(stale_buf, { force = true })

  -- ------------------------------------------------------------ inline code

  config.setup({
    default_text_hl = nil,
    debug_enabled = false,
    enable_inline_code = true,
    enable_keywords = true,
    enable_function_names = true,
    enable_bracket_highlighting = false,
    languages = { probe = { words = { 'zzkw' }, hl = 'Keyword' } },
    treesitter = NO_TS,
  })

  local inline_buf = H.scratch('markdown', { 'text `zzkw` and `zzfn()` here' })
  highlighter.clear_buffer(inline_buf)
  highlighter.highlight_inline_codes(inline_buf)
  local inline_marks = H.marks(inline_buf, NS)
  eq(count_hl(inline_marks, 'Keyword'), 1, 'keywords are highlighted inside inline code')
  eq(count_hl(inline_marks, 'Function'), 1, 'and so are function names')
  vim.api.nvim_buf_delete(inline_buf, { force = true })

  -- A span with a longer delimiter starts its content after ALL opening
  -- backticks, and a default_text_hl mark stops before the closing ones.
  config.setup({
    default_text_hl = 'Comment',
    enable_inline_code = true,
    enable_keywords = true,
    enable_bracket_highlighting = false,
    languages = { probe = { words = { 'zzkw' }, hl = 'Keyword' } },
    treesitter = NO_TS,
  })
  local multi_buf = H.scratch('markdown', { 'a ``zzkw x`` b' })
  highlighter.clear_buffer(multi_buf)
  highlighter.highlight_inline_codes(multi_buf)
  local multi_marks = H.marks(multi_buf, NS)
  local function mark_for(group)
    for _, m in ipairs(multi_marks) do
      if m.hl == group then
        return m
      end
    end
  end
  local kw = mark_for('Keyword')
  ok(kw ~= nil, 'multi-backtick: the keyword is highlighted')
  eq(kw and kw.col, 4, 'multi-backtick: the keyword starts after both opening backticks')
  local dim = mark_for('Comment')
  ok(dim ~= nil, 'multi-backtick: default_text_hl is applied')
  eq(dim and dim.col, 4, 'multi-backtick: default_text_hl starts after both opening backticks')
  eq(
    dim and dim.end_col,
    11,
    'multi-backtick: default_text_hl ends as for a single delimiter (content + one closing backtick)'
  )
  vim.api.nvim_buf_delete(multi_buf, { force = true })

  config.setup({ enable_inline_code = false, treesitter = NO_TS })
  local off_buf = H.scratch('markdown', { 'text `zzkw` here' })
  highlighter.clear_buffer(off_buf)
  highlighter.highlight_inline_codes(off_buf)
  eq(#H.marks(off_buf, NS), 0, 'the feature flag switches inline highlighting off')
  vim.api.nvim_buf_delete(off_buf, { force = true })

  -- --------------------------------------------------- treesitter addition
  --
  -- Best-effort and additive: an unmapped language, an empty block or a
  -- missing grammar all answer `false` without touching the buffer. The lua
  -- grammar ships with Neovim, so the success path is real rather than mocked.

  local hl_ts = require('color_my_ascii.highlighter_ts')
  local ts_ns = vim.api.nvim_create_namespace('ColorMyAsciiTestTs')
  local ts_buf = H.scratch('markdown', { '```ascii-lua', 'local x = 1', '```' })
  ---@type ColorMyAscii.Block
  local ts_block = { start_line = 0, end_line = 2, lines = { 'local x = 1' }, fence_line = '```ascii-lua' }

  eq(hl_ts.highlight_block(ts_buf, ts_block, nil, ts_ns), false, 'no detected language -> no treesitter pass')
  eq(hl_ts.highlight_block(ts_buf, ts_block, 'llvm', ts_ns), false, 'a language with no grammar mapping -> false')
  eq(
    hl_ts.highlight_block(ts_buf, { start_line = 0, end_line = 1, lines = {}, fence_line = '' }, 'lua', ts_ns),
    false,
    'an empty block -> false'
  )

  if pcall(vim.treesitter.language.add, 'lua') then
    eq(hl_ts.highlight_block(ts_buf, ts_block, 'lua', ts_ns), true, 'the lua grammar produces a real pass')
    local ts_marks = H.marks(ts_buf, 'ColorMyAsciiTestTs')
    ok(#ts_marks > 0, 'and writes capture extmarks')
    local captured = false
    for _, m in ipairs(ts_marks) do
      if type(m.hl) == 'string' and m.hl:sub(1, 1) == '@' then
        captured = true
      end
      eq(m.row, 1, "every capture lands on the block's single content row")
    end
    ok(captured, 'the highlight groups are treesitter capture names')
  end
  vim.api.nvim_buf_delete(ts_buf, { force = true })

  config.setup({})

  -- -------------------------------------------------- long lines, repeated words
  --
  -- A keyword that stands n times in a line was looked up n times, each time
  -- painting all n places: n * n marks, millions for a line of a few kB.

  config.setup({ treesitter = NO_TS, languages = { rep = { words = { 'zzrep' }, hl = 'Keyword' } } })
  local words = ('zzrep '):rep(300)
  local rep_marks, rep_buf = paint({ '```ascii-rep', words, '```' })
  eq(count_hl(rep_marks, 'Keyword'), 300, 'a block paints a repeated keyword once per place')
  vim.api.nvim_buf_delete(rep_buf, { force = true })

  rep_buf = H.scratch('markdown', { '`' .. words .. '`' })
  highlighter.highlight_inline_codes(rep_buf)
  eq(count_hl(H.marks(rep_buf, NS), 'Keyword'), 300, 'so does inline code')
  vim.api.nvim_buf_delete(rep_buf, { force = true })

  -- One long word (base64, a hash) took time that grows with its square. Measured against the same length of
  -- short words, so a slow machine does not matter.
  config.setup({ treesitter = NO_TS })
  local function cost(line)
    local best = math.huge
    for _, doc in ipairs({ { '```ascii', line, '```' }, { '`' .. line .. '`' } }) do
      local b = H.scratch('markdown', doc)
      local fastest = math.huge
      for _ = 1, 3 do
        local t = vim.uv.hrtime()
        if #doc == 1 then
          highlighter.highlight_inline_codes(b)
        else
          highlighter.highlight_block(b, parser.find_ascii_blocks(b)[1])
        end
        fastest = math.min(fastest, vim.uv.hrtime() - t)
      end
      best = best == math.huge and fastest or math.max(best, fastest)
      vim.api.nvim_buf_delete(b, { force = true })
    end
    return best
  end
  local short, long = cost(('zz '):rep(6000)), cost(('z'):rep(18000))
  ok(
    long < short * 20,
    ('one word of 18 kB is no slower than many: %.0f ms against %.0f ms'):format(long / 1e6, short / 1e6)
  )

  local call_marks, call_buf = paint({ '```ascii', 'zz_a(zz_b  (1), zz_c)', '```' })
  ok(H.has_mark(call_marks, 1, 0, 4, 'Function'), 'a name in front of a parenthesis')
  ok(H.has_mark(call_marks, 1, 5, 9, 'Function'), 'and one with blanks in between')
  eq(count_hl(call_marks, 'Function'), 2, 'and no other')
  vim.api.nvim_buf_delete(call_buf, { force = true })
  config.setup({})
end
