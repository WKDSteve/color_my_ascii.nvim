-- docs/TESTS/config_languages_spec.lua — config.languages extension point.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local config = require('color_my_ascii.config')

  -- valid custom language: merged into keywords, participates in lookups
  do
    config.setup({
      languages = {
        mylang = { words = { 'foo', 'bar' }, hl = 'Function', unique_words = { 'foo' } },
      },
    })
    local c = config.get()
    ok(c.keywords.mylang ~= nil, 'custom language merged into keywords')
    ok(c.keywords.lua ~= nil, 'built-in languages still present')
    eq(config.get_unique_language('foo'), 'mylang', 'unique-keyword lookup picks up the custom language')
    local langs = config.get_keyword_languages('foo')
    ok(langs ~= nil and #langs == 1 and langs[1].language == 'mylang', 'keyword lookup picks up the custom language')
  end

  -- invalid entry: skipped, doesn't break lookup construction or other entries
  do
    config.setup({
      languages = {
        mylang = { words = { 'foo' }, hl = 'Function' },
        badlang = { hl = 'Function' }, -- missing `words` -> invalid
      },
    })
    local c = config.get()
    ok(c.keywords.mylang ~= nil, 'valid sibling entry still merged despite an invalid one')
    ok(c.keywords.badlang == nil, 'invalid entry (missing words) is skipped')
  end

  -- a custom language can override a built-in one by reusing its name
  do
    config.setup({
      languages = {
        lua = { words = { 'override_word' }, hl = 'Special' },
      },
    })
    local c = config.get()
    eq(c.keywords.lua.hl, 'Special', 'custom entry overrides the built-in language of the same name')
    eq(#c.keywords.lua.words, 1, 'override replaces (not merges) the built-in word list')
  end

  config.setup({})

  -- ---- a bad highlight costs its own entry, not the whole configuration ------
  do
    local HL = { ok = { words = { 'zzgood' }, hl = { fg = '#112233' } } }
    local cases = {
      { 'languages.bad', { languages = { ok = HL.ok, bad = { words = { 'zzbad' }, hl = 5 } } } },
      { 'languages.bad', { languages = { ok = HL.ok, bad = { words = { 'zzbad' }, unique_words = 5, hl = 'X' } } } },
      { 'languages.bad', { languages = { ok = HL.ok, bad = { words = { 'zzbad' }, hl = { fg = 'nocolor' } } } } },
      { 'groups.bad', { languages = HL, groups = { bad = { chars = '§', hl = { bg = 'nocolor' } } } } },
      { 'overrides.§', { languages = HL, overrides = { ['§'] = { fg = 'nocolor' } } } },
      { 'default_text_hl', { languages = HL, default_text_hl = { fg = 'nocolor' } } },
    }
    for i, case in ipairs(cases) do
      case[2].enable_inline_code = false
      local label = ('case %d (%s): '):format(i, case[1])
      H.capture_notify(function()
        local done, err = pcall(config.setup, case[2])
        ok(done, label .. 'does not raise: ' .. tostring(err))
      end)
      eq(config.get().enable_inline_code, false, label .. 'the other options apply')
      ok(config.get_keyword_languages('zzgood') ~= nil, label .. 'the good language is there')
      -- the same line is notified only once per session, the list always has it
      ok(table.concat(config.issues(), '\n'):find(case[1], 1, true) ~= nil, label .. 'the bad entry is named')
    end
    config.setup({})
  end
end
