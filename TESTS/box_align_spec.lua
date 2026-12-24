-- TESTS/box_align_spec.lua — box_align.align() (:Fence align's algorithm).
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local align = require('color_my_ascii.box_align')

  -- ---- simple drift: right edge widened, content preserved -----------------
  do
    local out, changed = align.align({
      '┌────┐',
      '│ hi │',
      '│ world  │',
      '└────┘',
    })
    eq(changed, 1, 'drift: one box changed')
    eq(out[1], '┌────────┐', 'drift: top border widened')
    eq(out[2], '│ hi     │', 'drift: short interior row padded')
    eq(out[3], '│ world  │', 'drift: wide interior row unchanged (already the max)')
    eq(out[4], '└────────┘', 'drift: bottom border widened')
    for _, line in ipairs(out) do
      eq(vim.fn.strchars(line), vim.fn.strchars(out[1]), 'drift: every row has the same character count as the border')
    end
  end

  -- ---- ASCII (+/-/|) style works the same way -------------------------------
  do
    local out, changed = align.align({
      '+----+',
      '| hi |',
      '| world  |',
      '+----+',
    })
    eq(changed, 1, 'ascii: one box changed')
    eq(out[1], '+--------+', 'ascii: top border widened')
    eq(out[4], '+--------+', 'ascii: bottom border widened')
  end

  -- ---- missing right edge: added, never treated as "no box" ----------------
  do
    local out, changed = align.align({
      '┌────┐',
      '│ hi',
      '│ world │',
      '└────┘',
    })
    eq(changed, 1, 'missing edge: one box changed')
    eq(out[2], '│ hi    │', 'missing edge: right edge added with correct padding')
  end

  -- ---- already aligned: no-op, lines untouched ------------------------------
  do
    local input = { '┌────┐', '│ hi │', '└────┘' }
    local out, changed = align.align(input)
    eq(changed, 0, 'aligned: no boxes reported as changed')
    eq(out[1], input[1], 'aligned: top border byte-identical')
    eq(out[2], input[2], 'aligned: interior byte-identical')
    eq(out[3], input[3], 'aligned: bottom border byte-identical')
  end

  -- ---- non-box content (directory tree) is left completely untouched -------
  do
    local input = {
      'project/',
      '├── src/',
      '│   └── main.lua',
      '└── README.md',
    }
    local out, changed = align.align(input)
    eq(changed, 0, 'tree: no boxes detected')
    for i, line in ipairs(input) do
      eq(out[i], line, 'tree: line ' .. i .. ' untouched')
    end
  end

  -- ---- indentation before the box is preserved ------------------------------
  do
    local out = align.align({
      '  ┌───┐',
      '  │ a │',
      '  │ bb  │',
      '  └───┘',
    })
    ok(out[1]:sub(1, 2) == '  ', 'indent: leading whitespace kept on the border')
    ok(out[2]:sub(1, 2) == '  ', 'indent: leading whitespace kept on interior rows')
  end

  -- ---- two separate boxes in one block: handled independently --------------
  do
    local out, changed = align.align({
      '┌───┐',
      '│ a │',
      '└───┘',
      '',
      '┌────┐',
      '│ bb   │',
      '└────┘',
    })
    eq(changed, 1, 'two boxes: only the misaligned one counted')
    eq(out[1], '┌───┐', 'two boxes: first box (already fine) untouched')
    eq(out[5], '┌──────┐', 'two boxes: second box widened')
    eq(out[4], '', 'two boxes: blank separator line preserved')
  end

  -- ---- malformed "box" (junction chars instead of a real bottom border) ----
  -- must not be misdetected as a box at all.
  do
    local input = {
      '┌────┐',
      '│ a  │',
      '├────┤',
      '│ bb   │',
      '└────┘',
    }
    local out, changed = align.align(input)
    eq(changed, 0, 'malformed: not detected as any box')
    for i, line in ipairs(input) do
      eq(out[i], line, 'malformed: line ' .. i .. ' untouched')
    end
  end

  -- ---- double-width chars: edges line up by display width, not codepoints --
  do
    local out, changed = align.align({
      '┌────┐',
      '│ 日本 │',
      '│ ab │',
      '│ 😀 │',
      '└────┘',
    })
    eq(changed, 1, 'wide: one box changed')
    eq(out[1], '┌──────┐', 'wide: top border widened to the CJK row')
    eq(out[3], '│ ab   │', 'wide: ASCII row padded by display cells')
    eq(out[4], '│ 😀   │', 'wide: emoji row padded by display cells')
    for i, line in ipairs(out) do
      eq(
        vim.fn.strdisplaywidth(line),
        vim.fn.strdisplaywidth(out[1]),
        'wide: row ' .. i .. ' has the border display width'
      )
    end
  end

  -- ---- ambiwidth=double: box-drawing glyphs are two cells wide -------------
  do
    local saved = vim.o.ambiwidth
    vim.o.ambiwidth = 'double'
    local out = align.align({
      '┌──┐',
      '│ a │',
      '└──┘',
    })
    local want = vim.fn.strdisplaywidth(out[1])
    for i, line in ipairs(out) do
      eq(vim.fn.strdisplaywidth(line), want, 'ambiwidth=double: row ' .. i .. ' has the border display width')
    end
    vim.o.ambiwidth = saved
  end

  -- ---- ambiwidth=double with an odd gap: borders and rows must end together ----
  do
    local saved = vim.o.ambiwidth
    vim.o.ambiwidth = 'double'
    local ok_run, err = pcall(function()
      local out, changed = align.align({ '┌─┐', '│ a │', '└─┘' })
      eq(changed, 1, 'odd gap: the box is changed')
      local want = vim.fn.strdisplaywidth(out[1])
      for i, line in ipairs(out) do
        eq(vim.fn.strdisplaywidth(line), want, 'odd gap: row ' .. i .. ' has the border display width')
      end
      local _, again = align.align(out)
      eq(again, 0, 'odd gap: a second pass changes nothing (idempotent)')
    end)
    vim.o.ambiwidth = saved
    ok(ok_run, 'odd gap: ' .. tostring(err))
  end

  -- ---- empty input: no crash -------------------------------------------------
  do
    local out, changed = align.align({})
    eq(changed, 0, 'empty: no boxes')
    eq(#out, 0, 'empty: no lines')
  end

  -- ---- characters of more than one codepoint --------------------------------
  do
    local COMBINING = { '┌────┐', '│ e\204\129e │', '│ ab │', '└────┘' } -- e + U+0301
    local _, n = align.align(COMBINING)
    eq(n, 0, 'combining: a mark takes no cell of its own, the box is straight')

    local family = '\240\159\145\168\226\128\141\240\159\145\169\226\128\141\240\159\145\167' -- man ZWJ woman ZWJ girl
    local out
    out, n = align.align({ '┌───┐', '│ ' .. family .. ' │', '│ abc │', '└───┘' })
    eq(n, 1, 'emoji sequence: aligned')
    ok(out[2]:find(family, 1, true) ~= nil, 'emoji sequence: kept whole')
    for i = 2, #out do
      eq(vim.api.nvim_strwidth(out[i]), vim.api.nvim_strwidth(out[1]), 'emoji sequence: row ' .. i .. ' is as wide')
    end

    local broken = '│ \255\254 │'
    out = align.align({ '┌──┐', broken, '└──┘' })
    ok(out[2]:find('\255\254', 1, true) ~= nil, 'bytes that are no UTF-8 survive')
  end

  -- ---- a `|` in the text of a `│` box is no edge -----------------------------
  do
    local out = align.align({ '┌───┐', '│ a │ see x | y', '│ long │', '└───┘' })
    eq(
      table.concat(out, '\n'),
      '┌──────┐\n│ a    │ see x | y\n│ long │\n└──────┘',
      'text behind the box is not taken into it'
    )
    out = align.align({ '┌───────┐', '│ a | b', '│ c     │', '└───────┘' })
    eq(out[2], '│ a | b │', 'a missing edge is added behind the text, not made of its |')
    out = align.align({ '┌─────┐', '│ ab |', '└─────┘' })
    eq(out[2], '│ ab  |', 'an edge drawn with another character stays the edge')
  end
end
