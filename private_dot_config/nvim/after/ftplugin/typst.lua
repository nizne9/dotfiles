-- Typst per-buffer options. Sourced by Neovim after FileType=typst fires.
-- (expandtab is already true globally via core/options.lua.)

vim.bo.tabstop = 2
vim.bo.shiftwidth = 2
vim.opt_local.colorcolumn = '80'

local undo = 'setlocal tabstop< shiftwidth< colorcolumn<'
vim.b.undo_ftplugin = vim.b.undo_ftplugin and (vim.b.undo_ftplugin .. ' | ' .. undo) or undo
