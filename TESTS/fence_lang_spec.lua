-- TESTS/fence_lang_spec.lua — :Fence lang replaces the language word and nothing else on the fence line.
---@diagnostic disable: missing-fields

return function(H)
  local eq = H.eq
  local api = vim.api
  require('color_my_ascii.config').setup({})
  local lang = require('color_my_ascii.commands.fence.lang')

  local function changed(open)
    local buf = H.scratch('markdown', { open, 'x', (open:match('^%s*') or '') .. '```' })
    api.nvim_win_set_cursor(0, { 1, 0 })
    H.capture_notify(function()
      lang.run({ 'ts' })
    end)
    local out = api.nvim_buf_get_lines(buf, 0, 1, false)[1]
    api.nvim_buf_delete(buf, { force = true })
    return out
  end

  eq(changed('```js title="a.js"'), '```ts title="a.js"', 'attributes stay')
  eq(changed('```js{1,3}'), '```ts{1,3}', 'attributes without a blank stay')
  eq(changed('``` js'), '``` ts', 'the blank stays')
  eq(changed('```'), '```ts', 'a fence without a language')

  if not require('color_my_ascii.parser_ts').markdown_available() then
    print('n/a  no markdown treesitter parser: fences in list items are not read')
    return
  end
  local buf = H.scratch('markdown', { '- ```js', '  x', '  ```' })
  api.nvim_win_set_cursor(0, { 1, 0 })
  H.capture_notify(function()
    lang.run({ 'ts' })
  end)
  eq(api.nvim_buf_get_lines(buf, 0, 1, false)[1], '- ```ts', 'a fence behind a list marker')
  api.nvim_buf_delete(buf, { force = true })
end
