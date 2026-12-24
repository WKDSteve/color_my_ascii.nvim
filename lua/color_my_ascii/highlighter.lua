---@module 'color_my_ascii.highlighter'
--- Highlighter module for applying colors to ASCII art characters.
--- Uses extmarks for non-intrusive highlighting that doesn't modify buffer content.

local M = {}

local config = require('color_my_ascii.config')
local parser = require('color_my_ascii.parser')
local language_detector = require('color_my_ascii.language_detector')
local safe_api = require('color_my_ascii.utils.safe_api')
local highlighter_ts = require('color_my_ascii.highlighter_ts')

local api = vim.api
local notify = require('lib.nvim.notify').create('[color_my_ascii]')

--- Namespace ID for extmarks
---@type integer
local namespace = api.nvim_create_namespace('ColorMyAscii')

--- Storage for extmark IDs per buffer for efficient cleanup
---@type table<integer, integer[]>
local buffer_extmarks = {}

--- Clear all highlights in a buffer
---@param bufnr integer Buffer number to clear
function M.clear_buffer(bufnr)
  api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
  buffer_extmarks[bufnr] = nil
end

--- Extmark priority by the context of a mark, 100 for the rest. Neovim does not draw marks of one start and one priority
--- in the order they were set, and draws one that starts later over one that starts earlier: the muted text would hide
--- the first character of a line, and the `=` of a `:=` would show the color of the character over the keyword's.
--- All of them stay above the fence backgrounds (80 and 90, fence_hl) and below treesitter (150, highlighter_ts).
---@type table<string, integer>
local PRIORITY = { default = 95, keywords = 105 }

--- Apply highlighting to a single character range.
--- Takes the line's content from the caller instead of re-fetching it via the API,
--- since callers already hold it (from block.lines / inline.content) and this function
--- is invoked many times per line (once per character/keyword/function name).
---@param bufnr integer Buffer number
---@param line integer Line number (0-indexed)
---@param col_start integer Start column (0-indexed, byte offset)
---@param col_end integer End column (0-indexed, byte offset, exclusive)
---@internal
---@param hl_group string|ColorMyAscii.CustomHighlight Highlight group name (already resolved to a string at runtime, see config.resolve_highlight)
---@param context string Context for debug messages (e.g., "default", "chars", "keywords")
---@param line_content string Content of the line (used to validate columns)
local function highlight_range(bufnr, line, col_start, col_end, hl_group, context, line_content)
  local cfg = config.get()

  local priority = PRIORITY[context] or 100
  local ok, id, err = safe_api.set_extmark(bufnr, namespace, line, col_start, col_end, hl_group, line_content, priority)

  if ok then
    buffer_extmarks[bufnr] = buffer_extmarks[bufnr] or {}
    table.insert(buffer_extmarks[bufnr], id)
  elseif cfg.debug_enabled then
    notify.warn(string.format('line %d %s: Failed to set extmark: %s', line + 1, context, tostring(err)))
  end
end

--- The different tokens of a line. A keyword is painted wherever it stands in
--- the line, so a token that is repeated must not come up again: every repetition
--- would search the whole line and paint all of its places once more.
---@internal
---@param text string
---@return string[]
local function distinct_tokens(text)
  local seen, out = {}, {}
  for _, token in ipairs(parser.tokenize_line(text)) do
    if not seen[token] then
      seen[token] = true
      out[#out + 1] = token
    end
  end
  return out
end

--- The words of a line that are followed by a `(`. Word by word rather than with
--- one pattern for word and parenthesis: that one tries every start in a word
--- against every end, which takes seconds on a line of base64.
---@internal
---@param text string
---@return { name: string, from: integer, to: integer }[] found `from`/`to` 1-based, inclusive
local function called_names(text)
  local out = {}
  for from, name, stop in text:gmatch('()([%w_]+)()') do
    if text:find('^%s*%(', stop) then
      out[#out + 1] = { name = name, from = from, to = stop - 1 }
    end
  end
  return out
end

--- The entry of `word` that colors it as a keyword in a block of `language`, nil if it is none there.
---@internal
---@param word string
---@param language? string Detected language of the block (nil = a keyword of any language counts)
---@return { language: string, hl: string }|nil
local function keyword_in(word, language)
  local entries = config.get_keyword_languages(word)
  if not entries or not language then
    return entries and entries[1]
  end
  for _, entry in ipairs(entries) do
    if entry.language == language then
      return entry
    end
  end
  return nil
end

--- Detect and highlight function names (heuristic: word followed by '(')
---@internal
---@param bufnr integer Buffer number
---@param line_num integer Line number (0-indexed)
---@param line_content string Content of the line
---@param detected_language? string Detected language for this block (nil = all languages)
local function highlight_function_names(bufnr, line_num, line_content, detected_language)
  if not config.is_function_detection_enabled() then
    return
  end

  for _, call in ipairs(called_names(line_content)) do
    if not keyword_in(call.name, detected_language) then
      highlight_range(bufnr, line_num, call.from - 1, call.to, 'Function', 'function', line_content)
    end
  end
end

--- Highlight keywords in a line
---@internal
---@param bufnr integer Buffer number
---@param line_num integer Line number (0-indexed)
---@param line_content string Content of the line
---@param detected_language? string Detected language for this block (nil = all languages)
local function highlight_keywords(bufnr, line_num, line_content, detected_language)
  local user_config = config.get()

  if not user_config.enable_keywords then
    return
  end

  local tokens = distinct_tokens(line_content)

  for _, token in ipairs(tokens) do
    local keyword = keyword_in(token, detected_language)

    if keyword then
      local hl_group = keyword.hl

      if hl_group then
        local start_pos = 1

        while true do
          local match_start, match_end = line_content:find(token, start_pos, true)

          if not match_start then
            break
          end

          local before_char = match_start > 1 and line_content:sub(match_start - 1, match_start - 1) or ' '
          local after_char = match_end < #line_content and line_content:sub(match_end + 1, match_end + 1) or ' '

          local is_whole_word = not before_char:match('[%w_]') and not after_char:match('[%w_]')

          if is_whole_word then
            local col_start = match_start - 1
            local col_end = match_end
            if not col_end then
              col_end = col_start + #token
            end

            highlight_range(bufnr, line_num, col_start, col_end, hl_group, 'keywords', line_content)
          end

          start_pos = match_end + 1
        end
      end
    end
  end
end

--- Highlight individual characters in a line based on character groups
---@internal
---@param bufnr integer Buffer number
---@param line_num integer Line number (0-indexed)
---@param line_content string Content of the line
local function highlight_characters(bufnr, line_num, line_content)
  local chars = vim.fn.split(line_content, '\\zs')
  local byte_pos = 0

  for _, char in ipairs(chars) do
    local hl_group = config.get_char_highlight(char)

    if hl_group then
      local char_len = #char
      highlight_range(
        bufnr,
        line_num,
        byte_pos,
        byte_pos + char_len,
        hl_group,
        string.format('chars: char "%s" at pos %d', char, byte_pos),
        line_content
      )
    end

    byte_pos = byte_pos + #char
  end
end

--- Highlight an entire ASCII block
---@param bufnr integer Buffer number
---@param block ColorMyAscii.Block Block to highlight
function M.highlight_block(bufnr, block)
  local user_config = config.get()

  local detected_language = language_detector.detect_language(bufnr, block, block.fence_line)

  local content_start = block.start_line + 1

  for i, line_content in ipairs(block.lines) do
    local line_num = content_start + i - 1
    -- A comment_ascii line starts behind its comment prefix. Blanks in the prefix's place keep every
    -- column below a column of the buffer line, and no pass colors a blank.
    local col = block.cols and block.cols[i] or 0
    line_content = (' '):rep(col) .. line_content

    -- Pass 1: Apply default text highlight to entire line (lowest priority)
    if user_config.default_text_hl then
      highlight_range(bufnr, line_num, col, #line_content, user_config.default_text_hl, 'default', line_content)
    end

    -- Pass 2: Highlight special characters (will override default_text_hl)
    highlight_characters(bufnr, line_num, line_content)

    -- Pass 3: Highlight function names (higher priority)
    highlight_function_names(bufnr, line_num, line_content, detected_language)

    -- Pass 4: Highlight keywords (highest priority, will override everything)
    highlight_keywords(bufnr, line_num, line_content, detected_language)
  end

  -- Pass 5: Optional treesitter-based real syntax highlighting (best-effort, additive).
  -- Runs once for the whole block rather than per-line, since it parses the block's
  -- content as a single unit.
  local ts_cfg = user_config.treesitter
  if ts_cfg and ts_cfg.enabled and ts_cfg.syntax_highlight then
    local ok, err = pcall(highlighter_ts.highlight_block, bufnr, block, detected_language, namespace)
    if not ok and user_config.debug_enabled then
      notify.warn(string.format('Treesitter syntax highlighting error: %s', err))
    end
  end
end

--- Highlight inline code segments
---@param bufnr integer Buffer number
---@param range? ColorMyAscii.RowRange Only paint spans on these rows (nil = all)
---@param inline_codes? ColorMyAscii.InlineCode[] Already-parsed spans (nil = parse the buffer)
function M.highlight_inline_codes(bufnr, range, inline_codes)
  inline_codes = inline_codes or parser.find_inline_codes(bufnr)
  if range then
    inline_codes = vim.tbl_filter(function(inline)
      return inline.line >= range.first and inline.line <= range.last
    end, inline_codes)
  end
  local user_config = config.get()

  -- Cache full-line content per line number, fetched at most once per inline code segment
  -- (not once per character) since column bounds are validated against the full buffer line.
  ---@type table<integer, string>
  local line_cache = {}
  local function get_full_line(line_num)
    local cached = line_cache[line_num]
    if cached ~= nil then
      return cached
    end
    local fetched = api.nvim_buf_get_lines(bufnr, line_num, line_num + 1, false)[1] or ''
    line_cache[line_num] = fetched
    return fetched
  end

  for _, inline in ipairs(inline_codes) do
    local line_content = inline.content
    local delim = inline.delim or 1
    local content_start_col = inline.start_col + delim -- After the opening backticks
    local full_line = get_full_line(inline.line)

    -- Pass 1: Apply default text highlight if configured
    if user_config.default_text_hl then
      highlight_range(
        bufnr,
        inline.line,
        content_start_col,
        inline.end_col - (delim - 1), -- content plus the first closing backtick, as for a single delimiter
        user_config.default_text_hl,
        'default',
        full_line
      )
    end

    -- Pass 2: Highlight special characters in inline code
    local chars = vim.fn.split(line_content, '\\zs')
    local rel_byte_pos = 0

    for _, char in ipairs(chars) do
      local hl_group = config.get_char_highlight(char)

      if hl_group then
        local char_len = #char
        local abs_start = content_start_col + rel_byte_pos
        local abs_end = abs_start + char_len
        highlight_range(
          bufnr,
          inline.line,
          abs_start,
          abs_end,
          hl_group,
          string.format('chars: char "%s" at pos %d', char, rel_byte_pos),
          full_line
        )
      end

      rel_byte_pos = rel_byte_pos + #char
    end

    -- Pass 3: Highlight function names in inline code
    if config.is_function_detection_enabled() then
      for _, call in ipairs(called_names(line_content)) do
        if not config.get_keyword_languages(call.name) then
          local abs_start = content_start_col + call.from - 1
          local abs_end = content_start_col + call.to
          highlight_range(bufnr, inline.line, abs_start, abs_end, 'Function', 'function', full_line)
        end
      end
    end

    -- Pass 4: Highlight keywords in inline code (ALL keywords from ALL languages)
    if user_config.enable_keywords then
      local tokens = distinct_tokens(line_content)

      for _, token in ipairs(tokens) do
        local keyword_langs = config.get_keyword_languages(token)

        if keyword_langs then
          -- Use first matching language (no language detection for inline code)
          local hl_group = keyword_langs[1].hl

          local start_pos = 1
          while true do
            local match_start, match_end = line_content:find(token, start_pos, true)
            if not match_start then
              break
            end

            local before_char = match_start > 1 and line_content:sub(match_start - 1, match_start - 1) or ' '
            local after_char = match_end < #line_content and line_content:sub(match_end + 1, match_end + 1) or ' '
            local is_whole_word = not before_char:match('[%w_]') and not after_char:match('[%w_]')

            if is_whole_word then
              local abs_start = content_start_col + match_start - 1
              local abs_end = content_start_col + match_end
              highlight_range(bufnr, inline.line, abs_start, abs_end, hl_group, 'keywords', full_line)
            end

            start_pos = match_end + 1
          end
        end
      end
    end
  end
end

return M
