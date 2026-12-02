return {
  {
    'folke/which-key.nvim',
    event = 'VeryLazy',
    opts = {
      spec = {
        { '<leader>c', group = 'code' },
        { '<leader>f', group = 'find' },
        { '<leader>h', group = 'hunk' },
        { '<leader>m', group = 'mason' },
        { '<leader>t', group = 'treesitter' },
      },
    },
  },
}
