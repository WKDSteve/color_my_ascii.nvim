---@module 'color_my_ascii.commands.fence_check'
--- Provides a user command to detect unmatched fenced code blocks in the current buffer.
---
--- Fence matching rules (CommonMark):
---   - Outside a block every fence opens one, also behind a list marker or in a quote
---   - A block is closed by a fence of the same character, at least as long, with nothing behind it; a fence of the
---     other character is content, and a block in a quote ends with the quote
---
--- This implements a simple state machine: outside block / inside block.

local api = vim.api
local notify = require('lib.nvim.notify').create('[color_my_ascii]')

local M = {}

--- Pattern that matches a fenced code line.
--- Captures fence sequence and optional language specifier.
---@type string
local FENCE_PATTERN = '^%s*(```+)%s*(.*)$'
local TILDE_FENCE_PATTERN = '^%s*(~~~+)%s*(.*)$'

--- Information about an open fence.
---@class OpenFence
---@field line integer Line number (1-indexed)
---@field lang string Language specifier
---@field fence string Fence sequence
---@field quoted boolean Whether the block is in a quote

--- Checks the current buffer for unmatched fenced code blocks.
--- Reports line numbers and fence types.
function M.check_current_buffer()
  local bufnr = api.nvim_get_current_buf()
  local lines = api.nvim_buf_get_lines(bufnr, 0, -1, false)

  --- State: are we currently inside a code block?
  local in_block = false

  --- Information about the currently open fence (nil if not in block).
  ---@type OpenFence?
  local open_fence = nil

  --- Collected problems.
  ---@type string[]
  local problems = {}

  local function report_unclosed()
    ---@cast open_fence -?
    problems[#problems + 1] = string.format(
      'Line %d: opening fence %s%s without matching closing fence',
      open_fence.line,
      open_fence.fence,
      open_fence.lang ~= '(empty)' and open_fence.lang or ''
    )
  end

  for i = 1, #lines do
    local line = lines[i]

    -- A block in a quote ends where the quote does, closed or not.
    if in_block and open_fence.quoted and not line:find('^%s*>') then
      report_unclosed()
      in_block, open_fence = false, nil
    end

    -- A fence may stand in a quote or behind a list marker; inside a block only the block's own quote counts.
    local text = line
    ---@cast open_fence -? -- set whenever `in_block`, and read only then
    if not in_block or open_fence.quoted then
      text = text:gsub('^[%s>]*', '')
    end
    if not in_block then
      text = text:gsub('^[-*+]%s+', ''):gsub('^%d+[.)]%s+', '')
    end

    -- Try backtick fence
    local fence, lang = text:match(FENCE_PATTERN)

    -- Try tilde fence
    if not fence then
      fence, lang = text:match(TILDE_FENCE_PATTERN)
    elseif lang:find('`', 1, true) then
      fence = nil -- "```code``` in a sentence" is inline code, not a fence
    end

    -- Inside a block, a fence of the other character is content.
    ---@cast open_fence -?
    if fence and in_block and fence:sub(1, 1) ~= open_fence.fence:sub(1, 1) then
      fence = nil
    end

    if fence then
      ---@cast open_fence -?
      -- Normalize language (trim whitespace)
      lang = vim.trim(lang or '')

      if not in_block then
        -- We're OUTSIDE a block: this fence MUST be opening
        in_block = true
        open_fence = {
          line = i,
          lang = lang == '' and '(empty)' or lang,
          fence = fence,
          quoted = line:find('^%s*>') ~= nil,
        }
      elseif #fence < #open_fence.fence then
        problems[#problems + 1] = string.format(
          'Line %d: fence %s too short to close block opened at line %d with %s',
          i,
          fence,
          open_fence.line,
          open_fence.fence
        )
      elseif lang == '' then
        in_block = false
        open_fence = nil
      else
        problems[#problems + 1] =
          string.format('Line %d: fence with a language does not close the block opened at line %d', i, open_fence.line)
      end
    end
  end

  -- Check if block is still open at EOF
  if in_block and open_fence then
    report_unclosed()
  end

  -- Report results
  if #problems == 0 then
    notify.info('No unmatched fenced code blocks found')
    return
  end

  notify.warn('Unmatched fenced code blocks detected:')
  for _, msg in ipairs(problems) do
    notify.warn(msg)
  end
end

return M
