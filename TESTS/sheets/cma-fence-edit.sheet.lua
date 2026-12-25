-- Live check of the `:Fence` commands that change text: wrap, unwrap, lang, import, align in the buffer; export into a
-- file, with its question before an existing one; open, whose split goes back into the block on `:w`. Files lie in a
-- temp folder. What stands around the block is compared each time.
return {
  id = 'cma.fence-edit',
  feature = 'cma.fence-edit',
  title = ':Fence wrap, unwrap, lang, import, align, export and open change the block and nothing beside it',
  minit = 'TESTS/sheets/minit.lua',
  sizes = { { rows = 40, cols = 120 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua')
      _G.dir = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(_G.dir, 'p')
      vim.cmd.cd(vim.fn.fnameescape(_G.dir))
      vim.fn.writefile({ 'from = 1', 'file = 2' }, 'in.lua')
      vim.fn.writefile({ 'mine' }, 'taken.lua')
      _G.read = function(name) return vim.fn.filereadable(name) == 1 and table.concat(vim.fn.readfile(name), '|') or nil end
      _G.md = _G.boot({ 'before', 'a = 1', 'b = 2', 'after' })
      _G.is = function(want) return table.concat(vim.api.nvim_buf_get_lines(_G.md, 0, -1, false), '|') == want end
      -- the question holds the path of the temp folder and wraps where that is long
      _G.asks = function(text)
        local shown = _G.buftext():gsub('%s+', ' ')
        return vim.api.nvim_win_get_config(0).relative ~= '' and shown:find(text, 1, true) ~= nil
      end]],
      note = 'a markdown buffer without a fence, two files beside it',
    },
    { keys = ':2,3Fence wrap lua<CR>' },
    { expect = [[_G.is('before|```lua|a = 1|b = 2|```|after')]], note = 'wrap: a fence around the two lines' },
    { keys = '3G:Fence lang python<CR>' },
    { expect = [[_G.is('before|```python|a = 1|b = 2|```|after')]], note = 'lang: the tag only' },
    { keys = ':Fence import nothing.lua<CR>' },
    {
      expect = [[_G.noted('file not readable') and _G.is('before|```python|a = 1|b = 2|```|after')]],
      note = 'import of a missing file is refused, the block stays',
    },
    { keys = ':Fence import in.lua<CR>' },
    { expect = [[_G.is('before|```python|from = 1|file = 2|```|after')]], note = 'import: the text of the file' },
    { keys = 'u' },
    { expect = [[_G.is('before|```python|a = 1|b = 2|```|after')]], note = 'one undo brings the old text back' },

    { keys = ':Fence export new.lua<CR>' },
    { wait = [[_G.read('new.lua') == 'a = 1|b = 2']], timeout = 5000, note = 'export: the text without the fences' },
    { keys = ':Fence export taken.lua<CR>' },
    { wait = [[_G.asks('exists. Overwrite?')]], timeout = 5000, note = 'it asks before an existing file' },
    { keys = '<CR>', note = 'the focused answer' },
    {
      wait = [[_G.noted('export cancelled') and _G.read('taken.lua') == 'mine']],
      timeout = 5000,
      note = 'is No: the file is as it was',
    },
    { keys = ':Fence export taken.lua --replace<CR>' },
    { wait = [[_G.asks('exists. Overwrite?')]], timeout = 5000 },
    { keys = 'y' },
    {
      wait = [[_G.read('taken.lua') == 'a = 1|b = 2' and _G.is('before|[taken.lua](./taken.lua)|after')]],
      timeout = 5000,
      note = 'yes: written, and --replace leaves a link in place of the block',
    },
    { keys = 'u' },
    { expect = [[_G.is('before|```python|a = 1|b = 2|```|after')]] },

    { keys = '3G:Fence open --split<CR>' },
    {
      wait = [[vim.api.nvim_get_current_buf() ~= _G.md and vim.bo.filetype == 'python' and _G.buftext() == 'a = 1\nb = 2']],
      timeout = 5000,
      note = 'open: the block in a split of its language',
    },
    { keys = 'Goc = 3<Esc>:silent w<CR>' },
    {
      expect = [[_G.is('before|```python|a = 1|b = 2|c = 3|```|after') and not vim.bo.modified]],
      note = ':w puts it back into the block',
    },
    {
      lua = [[vim.api.nvim_buf_set_lines(_G.md, 2, 3, false, { 'a = 99' })]],
      note = 'the block is changed in the document meanwhile',
    },
    { keys = 'God = 4<Esc>' },
    { expect = [[pcall(vim.cmd, 'write') == false]], note = ':w fails' },
    {
      wait = [[_G.noted('not written back') and vim.bo.modified]],
      timeout = 5000,
      note = 'the reason is said, and the split stays unsaved',
    },
    { expect = [[_G.is('before|```python|a = 99|b = 2|c = 3|```|after')]] },
    { keys = ':bwipeout!<CR>' },

    { lua = [[vim.api.nvim_set_current_win(vim.fn.bufwinid(_G.md)); vim.v.errmsg = '']] },
    { keys = '3G:Fence unwrap<CR>' },
    { expect = [[_G.is('before|a = 99|b = 2|c = 3|after')]], note = 'unwrap: the fences go, the text stays' },
    {
      lua = [[vim.api.nvim_buf_set_lines(_G.md, 0, -1, false, { 'x', '```', '┌───┐', '│ long │', '└───┘', '```', 'y' })]],
      note = 'a box with one row too long',
    },
    { keys = '4G:Fence align<CR>' },
    {
      expect = [[_G.is('x|```|┌──────┐|│ long │|└──────┘|```|y')]],
      note = 'align: the edges stand in one column',
    },
    { expect = [[vim.v.errmsg == '']], note = 'no error' },
    { lua = [[vim.cmd.cd(vim.fn.fnameescape(vim.fs.dirname(_G.dir)))]], note = 'out of the folder' },
  },
}
