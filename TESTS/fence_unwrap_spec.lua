-- TESTS/fence_unwrap_spec.lua — :Fence unwrap keeps the list marker that shares a line with the fence.
---@diagnostic disable: missing-fields

return function(H)
  local eq = H.eq
  local api = vim.api
  require('color_my_ascii.config').setup({})
  if not require('color_my_ascii.parser_ts').markdown_available() then
    print('n/a  no markdown treesitter parser: fences in list items are not read')
    return
  end
  local wrap = require('color_my_ascii.commands.fence.wrap')

  local function unwrapped(lines)
    local buf = H.scratch('markdown', lines)
    api.nvim_win_set_cursor(0, { 1, 0 })
    H.capture_notify(function()
      wrap.unwrap({})
    end)
    local out = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '|')
    api.nvim_buf_delete(buf, { force = true })
    return out
  end

  eq(unwrapped({ '- ```sh', '  ls', '  pwd', '  ```', '- next' }), '- ls|  pwd|- next', 'list item keeps its marker')
  eq(unwrapped({ '1. ```', '   ```', 'after' }), '1.|after', 'empty block in a list item keeps the marker')
  eq(unwrapped({ '> - ```', '>   ls', '>   ```' }), '> - ls', 'list item in a quote')
  eq(unwrapped({ '> ```sh', '> ls', '> ```' }), '> ls', 'a quote needs nothing moved')
  eq(unwrapped({ '  ```sh', '  ls', '  ```' }), '  ls', 'an indented fence neither')
  eq(unwrapped({ '~~~md t="```"', 'x', '~~~' }), 'x', 'backticks behind a tilde fence are no fence')
end
