return {
  {
    'folke/snacks.nvim',
    priority = 900,
    lazy = false,
    opts = {
      bigfile = {
        enabled = true,
        size = 512 * 1024,
        setup = function(ctx)
          if vim.fn.exists(':NoMatchParen') ~= 0 then
            vim.cmd([[NoMatchParen]])
          end
          Snacks.util.wo(0, { foldmethod = 'manual', statuscolumn = '', conceallevel = 0 })
          vim.b[ctx.buf].completion = false
          vim.b[ctx.buf].minianimate_disable = true
          vim.b[ctx.buf].minihipatterns_disable = true
          vim.b[ctx.buf].snacks_indent = false
          vim.b[ctx.buf].disable_autoformat = true
        end,
      },
      quickfile = { enabled = false },
      indent = {
        enabled = true,
        animate = { enabled = false },
      },
      picker = { enabled = true },
      explorer = { enabled = true },
    },
    keys = {
      { '<leader>ff', function() Snacks.picker.files() end, desc = 'Find files' },
      { '<leader>fg', function() Snacks.picker.grep() end, desc = 'Live grep' },
      { '<leader>fb', function() Snacks.picker.buffers() end, desc = 'Buffers' },
      { '<leader>fh', function() Snacks.picker.help() end, desc = 'Help tags' },
      { '<leader>fr', function() Snacks.picker.resume() end, desc = 'Resume last' },
      { '<leader>fd', function() Snacks.picker.diagnostics() end, desc = 'Diagnostics' },
      { '<leader>fs', function() Snacks.picker.lsp_symbols() end, desc = 'Document symbols' },
      { '<leader>fS', function() Snacks.picker.lsp_workspace_symbols() end, desc = 'Workspace symbols' },
      { '<leader>e', function() Snacks.explorer() end, desc = 'File explorer' },
    },
  },
}
