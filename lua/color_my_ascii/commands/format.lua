---@module 'color_my_ascii.commands.format'
--- Formatting commands for markdown code blocks

local M = {}

local api = vim.api
local notify = require('lib.nvim.notify').create('[color_my_ascii]')

--- Ensure blank lines before and after all fenced code blocks
function M.ensure_blank_lines()
  local bufnr = api.nvim_get_current_buf()
  local lines = api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local line_count = #lines

  if not vim.bo[bufnr].modifiable then
    notify.warn("The buffer is not modifiable ('nomodifiable')")
    return
  end

  if line_count == 0 then
    notify.warn('Empty buffer')
    return
  end

  local changes = 0
  local new_lines = {}

  -- Which side a blank line belongs on depends on whether a fence opens or
  -- closes a block, so the walk has to track that. It used to treat every
  -- fence alike and, for each one, consume the *following* line before adding
  -- a blank after it -- for an opening fence that following line is the first
  -- line of content, so the blank was inserted INSIDE the block and the
  -- command mangled the very ASCII art this plugin exists to highlight.
  --
  -- `open` is the run of fence characters of the block the walk is in. Only a
  -- run of the same character, at least as long and with nothing behind it,
  -- closes it: a shorter fence inside a longer one is content, not a boundary.
  ---@type string|nil
  local open = nil

  for i = 1, line_count do
    local line = lines[i]
    local fence, rest = line:match('^%s*(```+)(.*)$')
    if not fence then
      fence, rest = line:match('^%s*(~~~+)(.*)$')
    end

    if fence and not open then
      -- Opening fence: the blank line belongs before it. Looking at what was
      -- already emitted (rather than at `lines[i - 1]`) keeps this idempotent
      -- when a blank was just inserted.
      if i > 1 and new_lines[#new_lines] ~= '' then
        table.insert(new_lines, '')
        changes = changes + 1
      end
      table.insert(new_lines, line)
      open = fence
    elseif fence and open and fence:sub(1, #open) == open and rest:match('^%s*$') then
      -- Closing fence: the blank line belongs after it.
      table.insert(new_lines, line)
      if i < line_count and lines[i + 1] ~= '' then
        table.insert(new_lines, '')
        changes = changes + 1
      end
      open = nil
    else
      table.insert(new_lines, line)
    end
  end

  if changes > 0 then
    -- Apply changes
    api.nvim_buf_set_lines(bufnr, 0, -1, false, new_lines)
    notify.info(string.format('Added %d blank line(s)', changes))
  else
    notify.info('No changes needed')
  end
end

return M
