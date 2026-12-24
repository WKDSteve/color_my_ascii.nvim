-- Live check: `:ColorMyAscii`, `toggle` (global) and `toggle buffer` switch the highlighting.
return {
  id = 'cma.toggle',
  feature = 'cma.toggle',
  title = ':ColorMyAscii toggle and toggle buffer',
  task = 'color_my_ascii.nvim/testblatt-bindings-checkliste',
  minit = 'TESTS/sheets/minit.lua',
  sizes = { { rows = 40, cols = 120 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua'); _G.buf = _G.boot({ '```ascii', '┌──┐', '```' }); _G.ink(); _G.plain()]],
    },
    { keys = ':ColorMyAscii<CR>' },
    {
      expect = [[require('color_my_ascii').get_state().buffers[_G.buf] == true]],
      note = 'the bare verb manages the buffer',
    },
    { hl = { row = 2, col = 1, cols = 4, fg = '#0000a1' }, note = 'the box is colored' },
    { keys = ':ColorMyAscii toggle buffer<CR>' },
    {
      expect = [[require('color_my_ascii').get_state().buffers[_G.buf] == nil]],
      note = 'toggle buffer switches this buffer off',
    },
    { hl = { row = 2, col = 1, cols = 4, fg = '#c0c0c0' }, note = 'the box is plain' },
    {
      expect = [[require('color_my_ascii').get_state().enabled == true]],
      note = 'without touching the global switch',
    },
    { keys = ':ColorMyAscii toggle buffer<CR>' },
    { expect = [[require('color_my_ascii').get_state().buffers[_G.buf] == true]], note = 'and on again' },
    { hl = { row = 2, col = 1, cols = 4, fg = '#0000a1' } },
    { keys = ':ColorMyAscii toggle<CR>' },
    { expect = [[require('color_my_ascii').get_state().enabled == false]], note = 'toggle switches everything off' },
    { hl = { row = 2, col = 1, cols = 4, fg = '#c0c0c0' } },
    { keys = ':ColorMyAscii toggle<CR>' },
    { expect = [[require('color_my_ascii').get_state().enabled == true]], note = 'and back on' },
    { hl = { row = 2, col = 1, cols = 4, fg = '#0000a1' } },
  },
}
