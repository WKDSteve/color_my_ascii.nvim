-- TESTS/fence_check_closing_spec.lua — check-fences calls a buffer clean only if every block is really closed.

return function(H)
  local ok = H.ok
  local api = vim.api

  local function check(lines)
    local buf = H.scratch('markdown', lines)
    local msgs = H.reload_notify({ 'color_my_ascii.commands.fence_check' }, function(mods)
      mods['color_my_ascii.commands.fence_check'].check_current_buffer()
    end)
    api.nvim_buf_delete(buf, { force = true })
    return msgs
  end
  local function clean(lines, label)
    ok(H.notified(check(lines), 'No unmatched'), label)
  end
  local function reported(lines, needle, label)
    local msgs = check(lines)
    ok(not H.notified(msgs, 'No unmatched'), label .. ': not called clean')
    ok(H.notified(msgs, needle), label .. ': ' .. needle)
  end

  reported({ '~~~', 'x', '```' }, 'Line 1', 'backticks do not close tildes')
  reported({ '```', 'x', '~~~' }, 'Line 1', 'tildes do not close backticks')
  reported({ '```', 'x', '```lua' }, 'does not close', 'a fence with a language closes nothing')
  reported({ '> ```', '> x', '', '```', 'y' }, 'Line 1', 'a block in a quote ends with the quote')
  clean({ '~~~', '```', 'x', '~~~' }, 'the other character is content')
  clean({ '- ```sh', '  ls', '  ```' }, 'a fence behind a list marker')
  clean({ '1. ```', '   x', '   ```' }, 'and behind a number')
  clean({ '> ```sh', '> ls', '> ```' }, 'a fence in a quote')
  clean({ '```', '> ```', '- ```', '```' }, 'markers inside a block are content')
end
