-- Live check: points 1 to 6 of TESTS/ScopedFence.md in the real markdown.nvim: with this plugin's fence API a Markdown
-- block is a document of its own for the table of contents, the heading keys, the anchor jump, the shift of all
-- headings and the folds. markdown.nvim is no dependency: a reported skip without it (CI), so no `feature`;
-- `fence_api_contract_spec.lua` holds the API, markdown.nvim's own specs what it does with a scanner of its own.
return {
  id = 'cma.scoped-fence',
  title = 'markdown.nvim on the fence API: contents, heading keys, anchor, shift and folds stay in the block',
  task = 'color_my_ascii.nvim/testblatt-bindings-checkliste',
  minit = 'TESTS/sheets/minit.lua',
  sizes = { { rows = 40, cols = 100 } },
  limits = { wait = 20000 },
  requires = {
    {
      lua = [[dofile('TESTS/sheets/_plugins.lua').has('markdown.nvim')]],
      reason = 'markdown.nvim is not there',
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua')
      local plugins = dofile(vim.fn.getcwd() .. '/TESTS/sheets/_plugins.lua')
      vim.g.mapleader, vim.g.maplocalleader = ' ', ','
      require('color_my_ascii').setup({})
      plugins.add('markdown.nvim')
      require('markdown').setup({ nav = { fences = false } })
      _G.doc = function()
        vim.cmd('enew!')
        vim.api.nvim_buf_set_lines(0, 0, -1, false, {
          '# Doc Title', '', '## Section A', '',
          '```markdown', '# Inner Title', '', '[in](#inner-b)', '', '## Inner A', '', '## Inner B', '```', '',
          '## Section B', '',
          '```python', '# a comment', 'x = 1', '# another', 'y = 2', '```', '', 'end',
        })
        vim.bo.filetype = 'markdown'
      end
      _G.on = function(text)
        vim.fn.cursor(1, 1)
        assert(vim.fn.search('\\V\\^' .. text, 'cW') > 0, text)
      end
      _G.at = function(text) return vim.api.nvim_get_current_line() == text end
      -- the lines from the fence ```markdown to its end, and the ones around it
      _G.split = function()
        local inside, outside, open = {}, {}, false
        for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
          if line == '```markdown' then
            open = true
          elseif line:sub(1, 3) == '```' then
            open = false
          else
            table.insert(open and inside or outside, line)
          end
        end
        return table.concat(inside, '\n'), table.concat(outside, '\n')
      end
      _G.doc()]],
    },
    { keys = ':checkhealth markdown<CR>' },
    {
      expect = [[_G.buftext():find('fenced_scope provider: color_my_ascii fence API', 1, true) ~= nil]],
      note = 'markdown.nvim says it uses this plugin',
    },

    -- 2. heading keys
    { lua = [[_G.doc(); _G.on('# Inner Title')]] },
    { keys = '<C-f>' },
    { expect = [[_G.at('## Inner A')]], note = 'in the block: the next heading of the block' },
    { keys = ']]' },
    { expect = [[_G.at('## Inner B')]] },
    { keys = '<C-f>' },
    { expect = [[_G.at('## Inner B')]], note = 'and never out of it' },
    { keys = '[[' },
    { expect = [[_G.at('## Inner A')]] },
    { keys = '1<Space><C-p>' },
    { expect = [[_G.at('# Inner Title')]], note = 'the title of the block for level 1, not the one of the file' },
    { keys = '<C-p>' },
    { expect = [[_G.at('# Inner Title')]] },
    { lua = [[_G.on('## Section A')]] },
    { keys = '<C-f>' },
    { expect = [[_G.at('## Section B')]], note = 'outside: over the block' },
    { keys = '<C-p>' },
    { expect = [[_G.at('## Section A')]] },

    -- 3. anchor jump
    { lua = [[_G.on('[in]')]] },
    { keys = 'mj' },
    { expect = [[_G.at('## Inner B')]], note = 'the anchor of the block' },

    -- 1. table of contents
    { lua = [[_G.on('## Inner A')]] },
    { keys = '<Space>toc' },
    {
      expect = [[(function()
        local inside, outside = _G.split()
        return inside:find('(#inner-a)', 1, true) ~= nil and inside:find('(#section-a)', 1, true) == nil
          and outside:find('(#', 1, true) == nil
      end)()]],
      note = 'in the block: the contents of the block, put into it',
    },
    { lua = [[_G.doc(); _G.on('## Section A')]] },
    { keys = '<Space>toc' },
    {
      expect = [[(function()
        local inside, outside = _G.split()
        return outside:find('(#section-a)', 1, true) ~= nil and outside:find('(#section-b)', 1, true) ~= nil
          and outside:find('(#inner-', 1, true) == nil and inside:find('(#inner-a)', 1, true) == nil
      end)()]],
      note = 'outside: the contents of the file, without the headings of the block',
    },

    -- 4. shift all headings
    { lua = [[_G.doc(); _G.on('## Inner A')]] },
    { keys = '<S-Right>' },
    {
      expect = [[(function()
        local inside, outside = _G.split()
        return inside:find('\n### Inner A', 1, true) ~= nil and inside:find('\n### Inner B', 1, true) ~= nil
          and outside:find('\n## Section A', 1, true) ~= nil and outside:find('\n## Section B', 1, true) ~= nil
          and outside:find('\n# a comment', 1, true) ~= nil
      end)()]],
      note = 'only those of the block',
    },
    { keys = '<S-Left>' },
    { expect = [[(_G.split()):find('\n## Inner A', 1, true) ~= nil]], note = 'and back' },

    -- 5. the switch
    { lua = [[_G.doc(); _G.on('## Section A')]] },
    { keys = ':Markdown scope off<CR>' },
    { keys = '<C-f>' },
    { expect = [[_G.at('# Inner Title')]], note = 'switched off: into the block, as without the feature' },
    { keys = ':Markdown scope on<CR>' },
    { lua = [[_G.on('## Section A')]] },
    { keys = '<C-f>' },
    { expect = [[_G.at('## Section B')]], note = 'and on again' },

    -- 6. folds
    { keys = 'zMggzR' },
    { lua = [[_G.on('## Section B'); vim.cmd('normal! zc')]] },
    {
      expect = [[vim.fn.foldclosedend('.') == vim.fn.line('$')]],
      note = 'the section folds to its end: the comments in the python block start none',
    },
    { keys = ':Markdown scope off<CR>' },
    { lua = [[_G.doc()]] },
    { keys = 'zMggzR' },
    { lua = [[_G.on('## Section B'); vim.cmd('normal! zc')]] },
    {
      expect = [[vim.fn.foldclosedend('.') == vim.fn.search('^# a comment', 'nw') - 1]],
      note = 'switched off, the first comment does',
    },
  },
}
