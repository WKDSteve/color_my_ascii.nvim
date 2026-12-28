---@module 'color_my_ascii.groups.box_drawing'
--- Box drawing character group definitions

-- Build character string
local chars = {
  -- Light box drawing
  '─',
  '│',
  '┌',
  '┐',
  '└',
  '┘',
  '├',
  '┤',
  '┬',
  '┴',
  '┼',
  -- Heavy box drawing
  '═',
  '║',
  '╔',
  '╗',
  '╚',
  '╝',
  '╠',
  '╣',
  '╦',
  '╩',
  '╬',
  -- Light and heavy combinations
  '╒',
  '╓',
  '╕',
  '╖',
  '╘',
  '╙',
  '╛',
  '╜',
  '╞',
  '╟',
  '╡',
  '╢',
  '╤',
  '╥',
  '╧',
  '╨',
  '╪',
  '╫',
  -- Rounded corners
  '╭',
  '╮',
  '╯',
  '╰',
  -- Diagonal lines
  '╱',
  '╲',
  '╳',
  -- Arc corners
  '╴',
  '╵',
  '╶',
  '╷',
}

---@type ColorMyAscii.CharGroup
return {
  -- Unicode box drawing characters (light, heavy, double, rounded)
  chars = table.concat(chars, ''),
  hl = 'Keyword',
}
