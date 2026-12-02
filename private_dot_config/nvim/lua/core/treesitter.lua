local M = {}

local parser_available = {}

local function lang_for_buf(bufnr)
  local filetype = vim.bo[bufnr].filetype
  if filetype == '' then
    return nil
  end
  return vim.treesitter.language.get_lang(filetype)
end

function M.is_normal_buffer(bufnr)
  return vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].buftype == ''
end

function M.has_parser(lang)
  if not lang then
    return false
  end
  if parser_available[lang] then
    return true
  end

  local ok, loaded = pcall(vim.treesitter.language.add, lang)
  if ok and loaded == true then
    parser_available[lang] = true
    return true
  end
  return false
end

function M.has_query(lang, name)
  if not M.has_parser(lang) then
    return false
  end

  local ok, query = pcall(vim.treesitter.query.get, lang, name)
  return ok and query ~= nil
end

function M.has_buf_query(bufnr, name)
  local lang = lang_for_buf(bufnr)
  return M.has_query(lang, name)
end

function M.start_highlight(bufnr)
  if not M.is_normal_buffer(bufnr) then
    return
  end

  local lang = lang_for_buf(bufnr)
  if M.has_query(lang, 'highlights') then
    local ok, err = pcall(vim.treesitter.start, bufnr, lang)
    if not ok then
      vim.notify_once(
        ('[treesitter] Failed to start highlight for %s: %s'):format(lang, tostring(err)),
        vim.log.levels.WARN
      )
    end
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup('UserTreesitter', { clear = true })

  -- Defensive registrations so built-in Treesitter works even without nvim-treesitter.
  vim.treesitter.language.register('bash', { 'sh', 'bash' })
  vim.treesitter.language.register('json', { 'jsonc' })

  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    callback = function(ev)
      M.start_highlight(ev.buf)
    end,
  })
end

return M
