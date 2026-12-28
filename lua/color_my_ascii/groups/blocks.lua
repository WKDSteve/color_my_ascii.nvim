---@module 'color_my_ascii.groups.blocks'
--- Block element character group definitions

-- Build character string
local chars = {
  -- Full and partial blocks
  '█',
  '▓',
  '▒',
  '░',
  -- Half blocks
  '▀',
  '▄',
  '▌',
  '▐',
  -- Quarter and eighth blocks
  '▖',
  '▗',
  '▘',
  '▝',
  '▞',
  '▟',
  -- Small blocks
  '■',
  '□',
  '▪',
  '▫',
  '▬',
  '▭',
  '▮',
  '▯',
  -- Shaded blocks
  '▰',
  '▱',
}

---@type ColorMyAscii.CharGroup
return {
  chars = table.concat(chars, ''),
  hl = 'Type',
}
