---@module 'color_my_ascii.box_align'
---@brief Straighten misaligned box-drawing edges in a block of text.
---@description
--- Detects simple rectangular boxes (a top border, one or more interior rows
--- bounded by a left/right vertical edge, a bottom border) and widens each
--- row so its right edge lands on one common column - the box's own widest
--- row decides that column, so content is only ever padded, never cut.
---
--- Deliberately narrow scope (v1): only the box's own width is touched.
--- Directory-tree connectors (├──/└──/│ indentation) are left alone; only
--- genuine 4-sided boxes (┌─┐ / │.../ └─┘, ╔═╗/║.../╚═╝, ╭─╮/│.../╰─╯, or
--- the ASCII +-|  style) are recognized. Column math uses nvim's display
--- width (`nvim_strwidth`, so double-width CJK/emoji and `ambiwidth=double`
--- are honoured); a terminal whose width table differs from nvim's can still
--- look off - that is outside what the plugin can see.

local M = {}

local CORNERS = {
  ['┌'] = true,
  ['┐'] = true,
  ['└'] = true,
  ['┘'] = true,
  ['╔'] = true,
  ['╗'] = true,
  ['╚'] = true,
  ['╝'] = true,
  ['╭'] = true,
  ['╮'] = true,
  ['╰'] = true,
  ['╯'] = true,
  ['+'] = true,
}
local HORIZ = { ['─'] = true, ['═'] = true, ['-'] = true }
local VERT = { ['│'] = true, ['║'] = true, ['|'] = true }

--- Display width of one char; a tab counts as one cell (same as the former
--- codepoint math, its real width depends on the column).
---@internal
---@param c string
---@return integer
local function cw(c)
  if c == '	' then
    return 1
  end
  return vim.api.nvim_strwidth(c)
end

--- Display width of `chars[1..k-1]`, i.e. the 0-based start column of char `k`.
---@internal
---@param chars string[]
---@param k integer
---@return integer
local function col(chars, k)
  local w = 0
  for i = 1, k - 1 do
    w = w + cw(chars[i])
  end
  return w
end

--- Split a line into the characters as they stand on screen: a combining mark or
--- the parts of an emoji sequence belong to the character before them, and only
--- the whole has a display width.
---@internal
---@param line string
---@return string[] chars
local function to_chars(line)
  return vim.fn.split(line, '\\zs')
end

---@internal
---@param chars string[]
---@return integer|nil idx 1-indexed position of the first non-blank char, or nil
local function first_nonblank(chars)
  for i, c in ipairs(chars) do
    if c ~= ' ' and c ~= '\t' then
      return i
    end
  end
  return nil
end

--- Whether `chars[from..]` is a valid top/bottom border: a corner, one or
--- more horizontal glyphs, a corner, then only blanks (if anything) to EOL.
---@internal
---@param chars string[]
---@param from integer
---@return integer|nil right_idx Index of the closing corner, or nil
local function border_span(chars, from)
  if not CORNERS[chars[from]] then
    return nil
  end
  local i = from + 1
  while chars[i] and HORIZ[chars[i]] do
    i = i + 1
  end
  if chars[i] and CORNERS[chars[i]] and i > from + 1 then
    for j = i + 1, #chars do
      if chars[j] ~= ' ' and chars[j] ~= '\t' then
        return nil
      end
    end
    return i
  end
  return nil
end

--- The right edge of a row whose left edge is `chars[left]`: the last character
--- drawn like the left edge. Another vertical one (a `|` in a `│` box) is the edge
--- only if nothing follows it, else it is text: `│ a | b`, `│ a │ see x|y`.
---@internal
---@param chars string[]
---@param left integer
---@return integer|nil idx
local function right_edge_of(chars, left)
  local last = nil
  for k = #chars, left + 1, -1 do
    if chars[k] == chars[left] then
      return k
    end
    if not last and chars[k] ~= ' ' and chars[k] ~= '\t' then
      last = k
    end
  end
  return last and VERT[chars[last]] and last or nil
end

---@class ColorMyAscii.BoxSpan
---@field top integer 1-indexed row index (into the `lines_chars` array) of the top border
---@field bottom integer Row index of the bottom border
---@field left integer Char column (1-indexed) of the left edge
---@field interior integer[] Row indices strictly between top and bottom

--- Find every simple box in a block of lines (already split into char arrays).
---@internal
---@param lines_chars string[][]
---@return ColorMyAscii.BoxSpan[]
local function find_boxes(lines_chars)
  local boxes = {}
  local n = #lines_chars
  local i = 1
  while i <= n do
    local chars = lines_chars[i]
    local left = first_nonblank(chars)
    if left and border_span(chars, left) then
      local interior = {}
      local j = i + 1
      while j <= n do
        local lchars = lines_chars[j]
        if lchars[left] and VERT[lchars[left]] then
          interior[#interior + 1] = j
          j = j + 1
        else
          break
        end
      end
      if #interior > 0 and j <= n then
        local bchars = lines_chars[j]
        if first_nonblank(bchars) == left and border_span(bchars, left) then
          boxes[#boxes + 1] = { top = i, bottom = j, left = left, interior = interior }
          i = j -- continue scanning right after this box (its bottom border
          -- could double as another box's top border, e.g. stacked boxes)
        end
      end
    end
    i = i + 1
  end
  return boxes
end

--- The horizontal glyph a border is drawn with (first one found, else the
--- style's default for its left corner).
---@internal
---@param chars string[]
---@param left integer
---@param right integer
---@return string
local function border_horiz(chars, left, right)
  for k = left + 1, right - 1 do
    if chars[k] and HORIZ[chars[k]] then
      return chars[k]
    end
  end
  return (chars[left] == '+') and '-' or '─'
end

--- The right-edge column this box should be widened/narrowed... only ever
--- widened... to: the widest row's own right-edge requirement.
---@internal
---@param lines_chars string[][]
---@param box ColorMyAscii.BoxSpan
---@return integer
local function box_target(lines_chars, box)
  local left = box.left
  local target = col(lines_chars[box.top], border_span(lines_chars[box.top], left) --[[@as integer]])

  local bottom_right = border_span(lines_chars[box.bottom], left)
  if bottom_right then
    target = math.max(target, col(lines_chars[box.bottom], bottom_right))
  end

  for _, li in ipairs(box.interior) do
    local chars = lines_chars[li]
    local right = right_edge_of(chars, left)
    local need
    if right then
      need = col(chars, right)
    else
      local last_nonblank = left
      for k = #chars, left + 1, -1 do
        if chars[k] ~= ' ' and chars[k] ~= '\t' then
          last_nonblank = k
          break
        end
      end
      need = col(chars, last_nonblank + 1) + 1 -- +1 pad space
    end
    if need > target then
      target = need
    end
  end

  -- The border fills the gap between the corners with whole glyphs; round the
  -- target up so a double-width glyph (ambiwidth=double) lands exactly on it
  -- and borders and interior rows end in the same column.
  local top = lines_chars[box.top]
  local corner_end = col(top, left) + cw(top[left])
  local hw = math.max(cw(border_horiz(top, left, border_span(top, left) --[[@as integer]])), 1)
  return corner_end + math.ceil((target - corner_end) / hw) * hw
end

---@internal
---@param chars string[]
---@param left integer
---@param right integer Current (possibly-too-narrow) right-corner index
---@param target integer Target display column of the right corner
---@return string
local function rewrite_border(chars, left, right, target)
  local left_corner = chars[left]
  local right_corner = chars[right]
  local horiz = border_horiz(chars, left, right)

  local out = {}
  for k = 1, left - 1 do
    out[#out + 1] = chars[k]
  end
  out[#out + 1] = left_corner
  local fill = math.floor((target - col(chars, left) - cw(left_corner)) / math.max(cw(horiz), 1))
  for _ = 1, fill do
    out[#out + 1] = horiz
  end
  out[#out + 1] = right_corner
  return table.concat(out)
end

---@internal
---@param chars string[]
---@param left integer
---@param target integer
---@return string
local function rewrite_interior(chars, left, target)
  local right = right_edge_of(chars, left)
  local left_edge = chars[left]
  local right_edge = right and chars[right] or left_edge

  local inner = {}
  local stop = (right or (#chars + 1)) - 1
  for k = left + 1, stop do
    inner[#inner + 1] = chars[k]
  end
  while #inner > 0 and (inner[#inner] == ' ' or inner[#inner] == '\t') do
    inner[#inner] = nil
  end

  local out = {}
  for k = 1, left do
    out[#out + 1] = chars[k]
  end
  for _, c in ipairs(inner) do
    out[#out + 1] = c
  end
  local inner_w = 0
  for _, c in ipairs(inner) do
    inner_w = inner_w + cw(c)
  end
  local pad = target - col(chars, left + 1) - inner_w
  for _ = 1, pad do
    out[#out + 1] = ' '
  end
  out[#out + 1] = right_edge
  if right then
    for k = right + 1, #chars do
      out[#out + 1] = chars[k]
    end
  end
  return table.concat(out)
end

--- Straighten every simple box found in `lines`, widening rows so each box's
--- right edge lands on one common column. Rows outside a detected box (and
--- boxes with a consistent width already) are returned unchanged.
---@param lines string[]
---@return string[] result
---@return integer boxes_changed Number of boxes whose width actually changed
function M.align(lines)
  local lines_chars = {}
  for i, line in ipairs(lines) do
    lines_chars[i] = to_chars(line)
  end

  local boxes = find_boxes(lines_chars)
  local out = vim.deepcopy(lines)
  local changed = 0

  for _, box in ipairs(boxes) do
    local target = box_target(lines_chars, box)
    local top_right = border_span(lines_chars[box.top], box.left) --[[@as integer]]
    local box_changed = target ~= col(lines_chars[box.top], top_right)

    if not box_changed then
      local bottom_right = border_span(lines_chars[box.bottom], box.left)
      box_changed = not bottom_right or col(lines_chars[box.bottom], bottom_right) ~= target
    end
    if not box_changed then
      for _, li in ipairs(box.interior) do
        local right = right_edge_of(lines_chars[li], box.left)
        if not right or col(lines_chars[li], right) ~= target then
          box_changed = true
          break
        end
      end
    end

    if box_changed then
      changed = changed + 1
      out[box.top] = rewrite_border(lines_chars[box.top], box.left, top_right, target)
      for _, li in ipairs(box.interior) do
        out[li] = rewrite_interior(lines_chars[li], box.left, target)
      end
      local bottom_right = border_span(lines_chars[box.bottom], box.left) --[[@as integer]]
      out[box.bottom] = rewrite_border(lines_chars[box.bottom], box.left, bottom_right, target)
    end
  end

  return out, changed
end

return M
