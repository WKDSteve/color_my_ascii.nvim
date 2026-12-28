---@module 'color_my_ascii.groups.arrows'
--- Arrow character group definitions

-- Build character string
local chars = {
  -- Basic arrows
  '←',
  '→',
  '↑',
  '↓',
  -- Double arrows
  '⇐',
  '⇒',
  '⇑',
  '⇓',
  -- Diagonal arrows
  '↖',
  '↗',
  '↘',
  '↙',
  '⇖',
  '⇗',
  '⇘',
  '⇙',
  -- Heavy arrows
  '⇠',
  '⇢',
  '⇡',
  '⇣',
  -- Long arrows
  '⟵',
  '⟶',
  '⟷',
  -- Curved arrows
  '↰',
  '↱',
  '↲',
  '↳',
  '↴',
  '↵',
  '⤴',
  '⤵',
  -- Harpoons
  '↼',
  '⇀',
  '↽',
  '⇁',
  -- Circular arrows
  '↶',
  '↷',
  '↺',
  '↻',
  -- Double-headed arrows
  '↔',
  '⇔',
  '⇄',
  '⇅',
  '⇆',
  '⇵',
  -- Special arrows
  '➔',
  '➘',
  '➙',
  '➚',
  '➛',
  '➜',
  '➝',
  '➞',
  '➟',
  '➠',
  '➡',
  '➢',
  '➣',
  '➤',
  '➥',
  '➦',
  '➧',
  '➨',
}

---@type ColorMyAscii.CharGroup
return {
  chars = table.concat(chars, ''),
  hl = 'Special',
}
