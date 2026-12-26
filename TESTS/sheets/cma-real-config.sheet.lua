-- Live check on the installed config (task color_my_ascii.nvim/abnahme-markdown-oeffnen-ohne-eager-setup-highlighting-
-- schem, color_my_ascii.nvim@c8f888b): lazy.nvim loads the plugin for `ft = "markdown"` with the user's opts. Without
-- a markdown file nothing of it is loaded; opening one loads it (the time is measured), colours the ```ascii block,
-- and holds the user's opts (`treesitter.block_detection = false` against the default true); `:ColorMyAscii
-- show-config` answers; a scheme switch recolours; `comment_ascii.enable = true` colours an ASCII comment of a Lua
-- file. A skip on CI and where there is no installed config (`config = "user"`).
local NS = "vim.api.nvim_create_namespace('ColorMyAscii')"

-- The foreground of the group of the first mark in the block (a scheme sets its colours).
local FG = '(function() local m = vim.api.nvim_buf_get_extmarks(0, '
  .. NS
  .. ', 0, -1, { details = true })[1]; if not m then return nil end; local g = m[4].hl_group; return g and vim.api.nvim_get_hl(0, { name = g, link = false }).fg end)()'

return {
  id = 'cma.real-config',
  title = 'color_my_ascii on the installed config: lazy on markdown, coloured, own opts, schemes, comment_ascii',
  task = 'color_my_ascii.nvim/abnahme-markdown-oeffnen-ohne-eager-setup-highlighting-schem',
  config = 'user',
  sizes = { { rows = 30, cols = 100 } },
  steps = {
    { wait = "package.loaded['lazy'] ~= nil", timeout = 20000, note = 'the config started' },
    { lua = [[dofile(vim.fn.getcwd() .. '/TESTS/sheets/_helpers.lua')]] },
    {
      expect = "package.loaded['color_my_ascii'] == nil and package.loaded['color_my_ascii.languages.lua'] == nil",
      note = 'without a markdown file nothing of the plugin is loaded',
    },
    {
      measure = "(function() local t = vim.uv.hrtime(); vim.cmd.edit('TESTS/sheets/fixtures/real-config.md');"
        .. ' return (vim.uv.hrtime() - t) / 1e6 end)()',
      name = 'open the first markdown file (whole config)',
      unit = 'ms',
      max = 15000,
      timeout = 20000,
      note = 'the first markdown file loads it',
    },
    { wait = "package.loaded['color_my_ascii'] ~= nil", timeout = 10000 },
    {
      measure = "require('lazy.core.config').plugins['color_my_ascii.nvim']._.loaded.time / 1e6",
      name = 'load color_my_ascii (lazy.nvim)',
      unit = 'ms',
      -- With the whole config 90 to 220 ms on OHANA (2026-12-26), 380 ms in a cold first run; the plugin
      -- alone takes about 40 ms, before c8f888b as after.
      max = 600,
      note = 'the time lazy.nvim took to load the plugin itself',
    },
    {
      wait = '#vim.api.nvim_buf_get_extmarks(0, ' .. NS .. ', 0, -1, {}) > 0',
      timeout = 10000,
      note = 'the ascii block is coloured',
    },
    {
      expect = "require('color_my_ascii.config').get().treesitter.block_detection == false",
      note = "the user's opts are in force (block_detection = false, the default is true)",
    },
    -- plugin roadmap testplan L4-API (task ALL/blaetter-fuer-den-plugin-roadmap-testplan-7-bloecke): another plugin
    -- (mdview's highlighter = "nvim") reads the colours through `highlight`, with no setup() of its own before
    {
      expect = "type(require('color_my_ascii').highlight) == 'table'"
        .. " and type(require('color_my_ascii').highlight.runs_for_block) == 'function'"
        .. " and type(require('color_my_ascii').highlight.attrs_for_group) == 'function'",
      note = 'L4-API: highlight has runs_for_block and attrs_for_group, only lazy.nvim set the plugin up',
    },
    {
      expect = "(function() local cma = require('color_my_ascii'); local b = cma.fences.list_blocks(0)[1];"
        .. ' if not b then return false end; local runs = cma.highlight.runs_for_block(0, b);'
        .. " local t = ''; for _, r in ipairs(runs[1] or {}) do t = t .. r.text end;"
        .. ' return #runs > 0 and t == vim.api.nvim_buf_get_lines(0, b.content_start, b.content_start + 1, false)[1] end)()',
      note = 'L4-API: and runs_for_block answers for the block on screen, its first row byte for byte',
    },
    {
      lua = '_G.forget(); vim.notify = function(msg) _G.notes[#_G.notes + 1] = tostring(msg) end',
      note = 'collect the notifications again: a notifier of the config took vim.notify since',
    },
    { keys = ':ColorMyAscii show-config<CR>' },
    {
      wait = "_G.noted('=== color_my_ascii.nvim Configuration ===')"
        .. " or vim.inspect(require('lib.nvim.notify.popup').history()):find('Configuration ===', 1, true) ~= nil",
      note = 'show-config answers (through vim.notify, or the popup of lib.nvim the config turns on)',
    },
    { lua = '_G.cma_fg = ' .. FG },
    { expect = '_G.cma_fg ~= nil', note = 'a mark of the block has a colour' },
    { keys = ':ColorMyAscii schemes switch nord<CR>' },
    { wait = FG .. ' ~= _G.cma_fg', timeout = 5000, note = 'the scheme nord recolours the block' },
    {
      lua = "require('color_my_ascii').setup(vim.tbl_deep_extend('force', require('color_my_ascii.config').get(),"
        .. ' { comment_ascii = { enable = true } }))',
      note = 'comment_ascii on, over the opts in force',
    },
    { lua = "vim.cmd.edit('TESTS/sheets/fixtures/real-config-comment.lua')" },
    {
      wait = '#vim.api.nvim_buf_get_extmarks(0, ' .. NS .. ', 0, -1, {}) > 0',
      timeout = 10000,
      note = 'the ASCII comment of the Lua file is coloured',
    },
  },
  judge = { 'The measured load time of the plugin: it holds the work of the other plugins of the config as well' },
}
