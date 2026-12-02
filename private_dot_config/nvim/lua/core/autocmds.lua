local treesitter = require('core.treesitter')

local M = {}

local function has_lsp_folds(bufnr)
  return next(vim.lsp.get_clients({
    bufnr = bufnr,
    method = 'textDocument/foldingRange',
  })) ~= nil
end

local function set_window_folds(win, method, expr)
  vim.wo[win][0].foldmethod = method
  vim.wo[win][0].foldexpr = expr or '0'
end

function M.configure_folds(bufnr, win)
  if not treesitter.is_normal_buffer(bufnr) or not vim.api.nvim_win_is_valid(win) then
    return
  end
  if vim.wo[win].diff then
    return
  end

  if treesitter.has_buf_query(bufnr, 'folds') then
    set_window_folds(win, 'expr', 'v:lua.vim.treesitter.foldexpr()')
    vim.w[win].user_folding_managed = true
  elseif has_lsp_folds(bufnr) then
    set_window_folds(win, 'expr', 'v:lua.vim.lsp.foldexpr()')
    vim.w[win].user_folding_managed = true
  elseif vim.w[win].user_folding_managed then
    if vim.wo[win].foldmethod == 'expr' then
      set_window_folds(win, 'manual')
    end
    vim.w[win].user_folding_managed = false
  end
end

local function configure_folds_for_buf(bufnr)
  if not treesitter.is_normal_buffer(bufnr) then
    return
  end
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    M.configure_folds(bufnr, win)
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup('UserFolding', { clear = true })

  vim.api.nvim_create_autocmd({ 'FileType', 'BufWinEnter', 'LspAttach' }, {
    group = group,
    callback = function(ev)
      configure_folds_for_buf(ev.buf)
    end,
  })
end

return M
