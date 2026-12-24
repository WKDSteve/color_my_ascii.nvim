-- Live check: the configurations of TESTS/FIXTURE-CONFIG.md, run as they stand there, on TESTS/FIXTURE.md: what each of
-- them switches on is colored on the drawn screen, what it switches off is plain. Then the edge cases of its checklist.
-- Each group has a color of its own (`_G.INK` in _helpers.lua). The blocks looked at are Rust, Go or no language at all,
-- so that no treesitter grammar of Neovim paints on top. Not looked at: brackets with the option off, they stay colored
-- through the group `operators` (pinned in highlighter_spec.lua, TESTS/README.md).
return {
  id = 'cma.fixture-config',
  feature = 'cma.languages',
  title = 'TESTS/FIXTURE-CONFIG.md: every configuration switches on and off what its matrix says; the edge cases',
  task = 'color_my_ascii.nvim/testblatt-bindings-checkliste',
  minit = 'TESTS/sheets/minit.lua',
  sizes = { { rows = 40, cols = 100 } },
  limits = { wait = 20000 },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua')
      _G.ink()
      _G.fixture_config(1)
      _G.fixture()]],
      note = 'the full configuration',
    },
    { expect = [[_G.said('Test configuration loaded!')]] },
    { lua = [[_G.show('## Test 1')]] },
    { hl = { text = '┌', fg = '#ff0000', bold = true }, note = 'the overrides' },
    { hl = { text = '└', fg = '#00ff00', bold = true } },
    { hl = { text = '─────', fg = '#0000a1' }, note = 'the rest of the box' },
    { hl = { text = 'Hello World', fg = '#0000a7' }, note = 'the text is muted' },
    { lua = [[_G.show('## Test 6')]] },
    { hl = { text = '┐', fg = '#0000a1' }, note = 'a fence without a tag' },
    { hl = { text = 'Empty', fg = '#0000a7' } },
    { lua = [[_G.show('## Test 7')]] },
    { hl = { text = 'func', fg = '#0000a6' }, note = 'inline code' },
    { hl = { text = '→', fg = '#0000a2' } },
    { hl = { text = ':=', fg = '#0000a6' } },
    { hl = { text = 'One uses', fg = '#c0c0c0' }, note = 'nothing outside of the backticks' },
    { lua = [[_G.show('## Test 14')]] },
    { hl = { text = 'struct', fg = '#0000a6' }, note = 'Rust' },
    { hl = { text = 'new', fg = '#0000a6' }, note = 'a function name' },
    { hl = { text = '{', fg = '#0000a5' }, note = 'a bracket' },
    { hl = { text = 'Person', fg = '#0000a7' } },
    { keys = ':DebugInlineCode<CR>' },
    {
      expect = [[_G.said('Found inline codes: 3') and _G.said("Keyword 'func' -> Function")]],
      note = 'its commands work',
    },
    { keys = ':DebugBrackets<CR>' },
    { expect = [[_G.said("'(' -> Operator")]] },
    { keys = ':DebugFences<CR>' },
    { expect = [[_G.noted('No unmatched fenced code blocks found')]] },

    { lua = [[_G.fixture_config(2)]], note = 'the minimal one: characters only' },
    { lua = [[_G.show('## Test 14')]] },
    { hl = { text = '┌──', fg = '#0000a1' } },
    { hl = { text = 'struct', fg = '#c0c0c0' }, note = 'no keywords' },
    { hl = { text = 'new', fg = '#c0c0c0' }, note = 'no function names' },
    { lua = [[_G.show('## Test 6')]] },
    { hl = { text = '┌', fg = '#c0c0c0' }, note = 'a fence without a tag is no ASCII block' },
    { lua = [[_G.show('## Test 7')]] },
    { hl = { text = 'func', fg = '#c0c0c0' }, note = 'no inline code' },
    { hl = { text = '→', fg = '#c0c0c0' } },

    { lua = [[_G.fixture_config(3)]], note = 'keywords only' },
    { lua = [[_G.show('## Test 14')]] },
    { hl = { text = 'struct', fg = '#0000a6' } },
    { hl = { text = 'new', fg = '#c0c0c0' } },
    { lua = [[_G.show('## Test 7')]] },
    { hl = { text = 'func', fg = '#c0c0c0' } },

    { lua = [[_G.fixture_config(4)]], note = 'the detection' },
    { lua = [[_G.show('## Test 14')]] },
    { hl = { text = 'struct', fg = '#0000a6' } },
    { hl = { text = 'new', fg = '#0000a6' } },
    { lua = [[_G.show('## Test 6')]] },
    { hl = { text = '┌', fg = '#c0c0c0' } },
    { lua = [[_G.show('## Test 7')]] },
    { hl = { text = 'func', fg = '#c0c0c0' } },

    { lua = [[_G.fixture_config(5)]], note = 'the text features' },
    { lua = [[_G.show('## Test 14')]] },
    { hl = { text = 'struct', fg = '#0000a6' } },
    { hl = { text = 'new', fg = '#0000a6' } },
    { hl = { text = '{', fg = '#0000a5' } },
    { hl = { text = 'Person', fg = '#666666' }, note = 'the text is muted in the color of the configuration' },
    { lua = [[_G.show('## Test 6')]] },
    { hl = { text = '┌', fg = '#0000a1' } },
    { lua = [[_G.show('## Test 7')]] },
    { hl = { text = 'func', fg = '#0000a6' } },

    {
      lua = [[_G.boot({
        '````ascii', '┌┐ outer', '```js', '→ inner', '```', '└┘ outer', '````', 'after → it', '',
        '```ascii', '```', '',
        '```ascii', ('─'):rep(3000) .. '→', 'ü日本👍─', '```', '',
        '```ascii', '★ open',
      })
      _G.ink()
      vim.wo.wrap = false
      _G.plain()]],
      note = 'a fence in a block, an empty block, a long line, wide characters, a block without its end',
    },
    { wait = [[#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace('ColorMyAscii'), 0, -1, {}) > 0]] },
    { hl = { row = 2, col = 1, cols = 2, fg = '#0000a1' }, note = 'the block around the shorter fence' },
    { hl = { row = 4, col = 1, fg = '#0000a2' }, note = 'goes on in it' },
    { hl = { row = 6, col = 1, cols = 2, fg = '#0000a1' }, note = 'and behind it' },
    { hl = { row = 8, col = 7, fg = '#c0c0c0' }, note = 'but not below its own end' },
    { hl = { row = 15, col = 8, fg = '#0000a1' }, note = 'behind an umlaut, wide characters and an emoji' },
    { lua = [[vim.fn.cursor(14, 1); vim.cmd('normal! $')]] },
    { hl = { text = '→', fg = '#0000a2' }, note = 'the end of the long line' },
    { keys = ':ColorMyAscii check-fences<CR>' },
    { expect = [[_G.noted('Unmatched fenced code blocks detected')]], note = 'the open one is reported' },
  },
}
