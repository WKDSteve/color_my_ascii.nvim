-- Live check: the background of the fence lines (point 7 of TESTS/ScopedFence.md): both lines of every fence over the
-- whole window width, in each preset, with a group or attributes of one's own, and after a colorscheme change.
return {
  id = 'cma.fence-highlight',
  feature = 'cma.fence-highlight',
  title = 'fence_line_highlight: every fence line over the whole width, the presets, own colors, a new colorscheme',
  task = 'color_my_ascii.nvim/testblatt-bindings-checkliste',
  minit = 'TESTS/sheets/minit.lua',
  sizes = { { rows = 30, cols = 80 } },
  limits = { wait = 20000 },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua')
      vim.o.termguicolors = true
      _G.theme = function()
        vim.api.nvim_set_hl(0, 'Normal', { fg = '#c0c0c0', bg = '#000000' })
        vim.api.nvim_set_hl(0, 'CursorLine', { bg = '#000011' })
        vim.api.nvim_set_hl(0, 'Visual', { bg = '#000022' })
        vim.api.nvim_set_hl(0, 'ColorColumn', { bg = '#000033' })
        vim.api.nvim_set_hl(0, 'DiffAdd', { bg = '#000044' })
      end
      _G.theme()
      _G.lines = function(opts)
        opts = vim.tbl_extend('force', { enable = true, apply_to = 'all' }, opts)
        require('color_my_ascii').setup({ fence_line_highlight = opts, fence_content_highlight = { enable = false } })
        vim.cmd('ColorMyAscii')
      end
      _G.fence_rows = function()
        local ns = vim.api.nvim_create_namespace('ColorMyAsciiFenceLine')
        local rows = {}
        for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})) do
          local row = m[2]
          rows[row] = true
        end
        return vim.tbl_count(rows)
      end
      _G.boot({ '```ascii', '+--+', '```', 'text', '```javascript', 'let x', '```', 'end' })
      _G.lines({ preset = 'accent' })]],
      note = 'as in ScopedFence.md: accent, on all fences',
    },
    {
      hl = { row = 1, col = 1, cols = 79, bg = '#000022' },
      note = 'the opening line, up to the gap at the right edge',
    },
    { hl = { row = 1, col = 80, bg = '#000000' }, note = 'which is one column (right_pad)' },
    { hl = { row = 3, col = 1, cols = 79, bg = '#000022' }, note = 'the closing one' },
    { hl = { row = 5, col = 1, cols = 79, bg = '#000022' }, note = 'and those of a javascript block' },
    { hl = { row = 7, col = 1, cols = 79, bg = '#000022' } },
    { hl = { row = 2, col = 1, cols = 80, bg = '#000000' }, note = 'not the text in it' },
    { hl = { row = 4, col = 1, cols = 80, bg = '#000000' }, note = 'nor between the blocks' },

    { lua = [[_G.lines({ preset = 'accent', respect_indent = false })]] },
    { hl = { row = 5, col = 1, cols = 80, bg = '#000022' }, note = 'without respect_indent the whole width' },
    { lua = [[_G.lines({ preset = 'subtle' })]] },
    { hl = { row = 5, col = 1, cols = 79, bg = '#000011' }, note = 'subtle' },
    { lua = [[_G.lines({ preset = 'bar' })]] },
    { hl = { row = 5, col = 1, cols = 79, bg = '#000033' }, note = 'bar' },
    { lua = [[_G.lines({ preset = 'underline' })]] },
    { hl = { row = 5, col = 1, cols = 13, underline = true, bg = '#000000' }, note = 'underline' },

    { lua = [[_G.lines({ preset = 'accent', open = 'DiffAdd', close = { fg = '#00ff00', bg = '#000055' } })]] },
    { hl = { row = 1, col = 1, cols = 79, bg = '#000044' }, note = 'a group for the opening line' },
    { hl = { row = 3, col = 4, cols = 76, bg = '#000055' }, note = 'attributes for the closing one' },

    { lua = [[_G.lines({ preset = 'accent' })]] },
    { keys = ':colorscheme habamax<CR>' },
    { lua = [[vim.api.nvim_set_hl(0, 'Visual', { bg = '#000066' })]] },
    { hl = { row = 1, col = 1, cols = 79, bg = '#000066' }, note = 'the lines come back after a colorscheme change' },

    { keys = 'Go```lua<CR>x<CR>```<Esc>', note = 'a fence typed below' },
    { wait = [[vim.api.nvim_buf_line_count(0) == 11 and _G.fence_rows() == 6]], note = 'gets its two lines as well' },
    { hl = { row = 11, col = 1, cols = 79, bg = '#000066' } },
  },
}
