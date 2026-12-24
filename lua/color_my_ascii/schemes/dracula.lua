---@module 'color_my_ascii.schemes.dracula'
--- Dracula color scheme for color_my_ascii.nvim
--- Vibrant, dark theme with purple and pink accents

---@type ColorMyAscii.Config
return {
  groups = {
    box_drawing = {
      chars = '─│┌┐└┘├┤┬┴┼═║╔╗╚╝╠╣╦╩╬╒╓╕╖╘╙╛╜╞╟╡╢╤╥╧╨╪╫╭╮╯╰╱╲╳╴╵╶╷',
      hl = { fg = '#bd93f9' }, -- Dracula purple
    },
    blocks = {
      chars = '█▓▒░▀▄▌▐▖▗▘▝▞▟■□▪▫▬▭▮▯▰▱',
      hl = { fg = '#6272a4' }, -- Dracula comment (blue-gray)
    },
    arrows = {
      chars = '←→↑↓⇐⇒⇑⇓↖↗↘↙⇖⇗⇘⇙⇠⇢⇡⇣⟵⟶⟷↰↱↲↳↴↵⤴⤵↼⇀↽⇁↶↷↺↻↔⇔⇄⇅⇆⇵➔➘➙➚➛➜➝➞➟➠➡➢➣➤➥➦➧➨',
      hl = { fg = '#ff79c6', bold = true }, -- Dracula pink
    },
    symbols = {
      chars = '•·∙●○◦‣▸▹►▻◂◃◄◅▲△▴▵▶▷▼▽▾▿◀◁◆◇★☆✦✧✶✴✵✷✸✓✔✗✘✕✖♠♣♥♦♩♪♫♬⊕⊗⊙⊚⊛※⁂⁎⁕℃℉°∞√∑∏∫≈≠≤≥',
      hl = { fg = '#ffb86c' }, -- Dracula orange
    },
    operators = {
      chars = '+-*/%=<>!&|^~:;,.?"\'`@#\\',
      hl = { fg = '#50fa7b' }, -- Dracula green
    },
  },

  overrides = {},

  default_hl = 'Normal',
  default_text_hl = { fg = '#6272a4' }, -- Dracula comment color

  enable_keywords = true,
  enable_language_detection = true,
  language_detection_threshold = 2,
  enable_function_names = true,
  enable_bracket_highlighting = true,
  treat_empty_fence_as_ascii = false,
  enable_inline_code = true,
}
