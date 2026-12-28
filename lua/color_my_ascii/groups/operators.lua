---@module 'color_my_ascii.groups.operators'
--- Operator and punctuation character group definitions

-- Build character string (each character only ONCE)
local chars = {
  -- Arithmetic operators
  '+',
  '-',
  '*',
  '/',
  '%',
  '=',
  -- Comparison operators
  '<',
  '>',
  -- Logical operators
  '!',
  '&',
  '|',
  '^',
  '~',
  -- No brackets: `enable_bracket_highlighting` adds them, in the color of this group
  -- Other punctuation
  ':',
  ';',
  ',',
  '.',
  '?',
  -- Quotes
  '"',
  "'",
  '`',
  -- Special
  '@',
  '#',
  -- Backslash
  '\\',
}

---@type ColorMyAscii.CharGroup
return {
  chars = table.concat(chars, ''),
  hl = 'Operator',
}
