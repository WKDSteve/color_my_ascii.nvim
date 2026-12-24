-- TESTS/sheets/_helpers.lua -- what every color_my_ascii test sheet needs in its child editor. Not a sheet
-- (`testing.sheet` only reads *.sheet.lua); a sheet's first step runs it with `dofile`, the child's cwd is
-- the project root. The directory is in the spec's @cache-inputs, so a change here re-runs the sheets.
--
-- Every notification is collected (the commands answer through `vim.notify`), nothing else is stubbed.

vim.o.swapfile = false
vim.opt.shortmess:append('I')

_G.notes = {}
vim.notify = function(msg)
  _G.notes[#_G.notes + 1] = tostring(msg)
end

---Whether a notification so far holds `text` (plain).
---@param text string
---@return boolean
function _G.noted(text)
  for _, n in ipairs(_G.notes) do
    if n:find(text, 1, true) then
      return true
    end
  end
  return false
end

---Forget the notifications so far.
function _G.forget()
  _G.notes = {}
end

---Open a markdown buffer with `lines` in the current window, the plugin set up for it.
---@param lines string[]
---@param opts? table  setup() options
---@return integer buf
function _G.boot(lines, opts)
  require('color_my_ascii').setup(opts or {})
  vim.cmd('enew')
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].filetype = 'markdown'
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  require('color_my_ascii').setup_buffer(buf)
  return buf
end

---All lines of the current buffer joined.
---@return string
function _G.buftext()
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
end

---Whether `text` stands somewhere on the drawn screen.
---@param text string
---@return boolean
function _G.screen_has(text)
  vim.cmd.redraw()
  for row = 1, vim.o.lines do
    local cells = {}
    for col = 1, vim.o.columns do
      cells[col] = vim.fn.screenstring(row, col)
    end
    if table.concat(cells):find(text, 1, true) then
      return true
    end
  end
  return false
end

-- A color of its own for every group the plugin paints with, so that `hl = { fg = ... }` tells which one is on top.
_G.INK = {
  Normal = '#c0c0c0',
  Keyword = '#0000a1', -- box characters
  Special = '#0000a2', -- arrows
  Delimiter = '#0000a3', -- symbols
  Type = '#0000a4', -- block characters
  Operator = '#0000a5', -- operators and brackets
  Function = '#0000a6', -- keywords and function names
  Comment = '#0000a7', -- the muted text of TESTS/FIXTURE-CONFIG.md
}

---Use those colors.
function _G.ink()
  vim.o.termguicolors = true
  for group, fg in pairs(_G.INK) do
    vim.api.nvim_set_hl(0, group, { fg = fg })
  end
end

---Take the colors of the Markdown syntax off the current buffer: what is left is the plugin's.
function _G.plain()
  pcall(vim.treesitter.stop)
  vim.bo.syntax = ''
end

---Open TESTS/FIXTURE.md without the colors of its own syntax.
function _G.fixture()
  vim.cmd.edit('TESTS/FIXTURE.md')
  _G.plain()
  vim.wo.wrap = false
end

---Scroll a heading of the fixture to the top of the window.
---@param heading string  "## Test 4"
function _G.show(heading)
  vim.fn.cursor(1, 1)
  assert(vim.fn.search('\\V' .. heading .. '\\>', 'cW') > 0, heading)
  vim.cmd('normal! zt')
end

---Run the `n`-th Lua block of TESTS/FIXTURE-CONFIG.md as it stands there; what it prints, then or later in one of its
---commands, goes to `_G.printed`.
---@param n integer
function _G.fixture_config(n)
  local blocks, open = {}, nil
  for line in io.lines(vim.fn.getcwd() .. '/TESTS/FIXTURE-CONFIG.md') do
    if line == '```lua' then
      open = {}
    elseif line == '```' and open then
      blocks[#blocks + 1] = table.concat(open, '\n')
      open = nil
    elseif open then
      open[#open + 1] = line
    end
  end
  _G.printed = {}
  local env = setmetatable({
    print = function(...)
      _G.printed[#_G.printed + 1] = table.concat(vim.tbl_map(tostring, { ... }), ' ')
    end,
  }, { __index = _G })
  setfenv(assert(loadstring(blocks[n], 'FIXTURE-CONFIG.md block ' .. n)), env)()
end

---Whether something printed so far holds `text` (plain).
---@param text string
---@return boolean
function _G.said(text)
  return table.concat(_G.printed, '\n'):find(text, 1, true) ~= nil
end
