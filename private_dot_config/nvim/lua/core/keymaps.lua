-- Built-in LSP keymaps in 0.11+: grn/gra/grr/gri/grt/grx/gO/K/<C-s>/[d/]d/<C-w>d
-- (gd/gD are bound per-buffer on LspAttach in lua/plugins/lsp.lua).

local map = function(mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { silent = true, desc = desc })
end

map('n', '<leader>w', '<cmd>w<CR>', 'Save file')
map('n', '<leader>q', '<cmd>q<CR>', 'Quit window')
map('n', '<Esc>', '<cmd>nohlsearch<CR>', 'Clear search highlight')

map('n', '<C-h>', '<C-w>h', 'Move to left window')
map('n', '<C-j>', '<C-w>j', 'Move to lower window')
map('n', '<C-k>', '<C-w>k', 'Move to upper window')
map('n', '<C-l>', '<C-w>l', 'Move to right window')

map('x', '<', '<gv', 'Indent left and reselect')
map('x', '>', '>gv', 'Indent right and reselect')
