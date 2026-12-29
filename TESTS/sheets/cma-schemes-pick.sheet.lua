-- Live check: `:ColorMyAscii schemes pick` in the real telescope.nvim: the selected scheme shows on the block while the
-- picker is open, `<CR>` keeps it, closing the picker brings back the one from before. telescope.nvim and plenary.nvim
-- are no dependency: a reported skip where one is missing (CI), so no `feature`; `commands_spec.lua` has the same on the
-- stand-in of lib.nvim.pick.
return {
  id = 'cma.schemes-pick',
  title = ':ColorMyAscii schemes pick: preview on the block, choose, cancel',
  task = 'color_my_ascii.nvim/testblatt-bindings-checkliste',
  minit = 'TESTS/sheets/minit.lua',
  sizes = { { rows = 40, cols = 120 } },
  limits = { wait = 20000 },
  requires = {
    {
      lua = [[dofile('TESTS/sheets/_plugins.lua').has('telescope.nvim', 'plenary.nvim')]],
      reason = 'telescope.nvim or plenary.nvim is not there',
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua')
      dofile(vim.fn.getcwd() .. '/TESTS/sheets/_plugins.lua').add('telescope.nvim', 'plenary.nvim')
      vim.o.termguicolors = true
      _G.boot({ '```ascii', '┌──┐', '```' })
      _G.selected = function()
        local entry = require('telescope.actions.state').get_selected_entry()
        local row = entry and entry.value.index
        return row and require('color_my_ascii.commands.schemes').get_scheme_names()[row]
      end]],
    },
    { hl = { row = 2, col = 1, cols = 4, group = 'Keyword' }, note = 'the box as it is without a scheme' },

    { input = ':ColorMyAscii schemes pick<CR>' },
    { wait = [[_G.screen_has('Color Schemes') and _G.screen_has('matrix')]], note = 'the picker lists the schemes' },
    { input = 'nord' },
    { wait = [[_G.selected() == 'nord' and _G.screen_has('1 / ')]] },
    { hl = { row = 2, col = 1, cols = 4, fg = '#88c0d0' }, note = 'the block behind the picker has the cyan of nord' },
    { input = '<BS><BS><BS><BS>matrix' },
    { wait = [[_G.selected() == 'matrix' and _G.screen_has('1 / ')]] },
    { hl = { row = 2, col = 1, cols = 4, fg = '#00ff00' }, note = 'and then the green of matrix' },
    { input = '<BS><BS><BS><BS><BS><BS>' },
    { wait = [[_G.screen_has('nord ') and _G.screen_has('matrix ')]], note = 'all of them again' },
    { lua = [[_G.was = _G.selected()]] },
    { input = '<Up>' },
    {
      wait = [[_G.selected() ~= _G.was and require('color_my_ascii.config').last_opts().scheme == _G.selected()]],
      note = 'the arrow keys show the next one too',
    },
    { input = 'matrix' },
    { wait = [[_G.selected() == 'matrix' and _G.screen_has('1 / ')]] },
    { hl = { row = 2, col = 1, cols = 4, fg = '#00ff00' } },
    { input = '<Esc><Esc>' },
    { wait = [[vim.bo.filetype == 'markdown' and vim.fn.mode() == 'n']] },
    { hl = { row = 2, col = 1, cols = 4, group = 'Keyword' }, note = 'closed without a choice: as before' },
    { expect = [[not _G.noted('Applied scheme')]] },

    { input = ':ColorMyAscii schemes pick<CR>' },
    { wait = [[_G.screen_has('Color Schemes') and _G.screen_has('matrix')]] },
    { input = 'nord' },
    { wait = [[_G.selected() == 'nord' and _G.screen_has('1 / ')]] },
    { input = '<CR>' },
    { wait = [[vim.bo.filetype == 'markdown' and _G.noted('Applied scheme: nord')]], note = 'chosen' },
    { hl = { row = 2, col = 1, cols = 4, fg = '#88c0d0' }, note = 'and on the block' },
  },
}
