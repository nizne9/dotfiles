return {
  {
    'stevearc/conform.nvim',
    event = 'BufWritePre',
    cmd = { 'ConformInfo' },
    opts = {
      formatters_by_ft = {
        lua = { 'stylua' },
        python = { 'ruff_fix', 'ruff_format' },
        rust = { 'rustfmt' },
        go = { 'goimports', 'gofmt', stop_after_first = true },
        javascript = { 'prettierd', 'prettier', stop_after_first = true },
        typescript = { 'prettierd', 'prettier', stop_after_first = true },
        json = { 'prettierd', 'prettier', stop_after_first = true },
        jsonc = { 'prettierd', 'prettier', stop_after_first = true },
        yaml = { 'prettierd', 'prettier', stop_after_first = true },
        bash = { 'shfmt' },
        sh = { 'shfmt' },
      },
      formatters = {
        -- Merge import sorting (`I`) into `ruff_fix` so Python saves run 2 ruff
        -- invocations instead of 3 (prepend_args would precede the `check` subcommand).
        ruff_fix = {
          args = {
            'check',
            '--fix',
            '--extend-select',
            'I',
            '--force-exclude',
            '--exit-zero',
            '--no-cache',
            '--stdin-filename',
            '$FILENAME',
            '-',
          },
        },
      },
      default_format_opts = {
        lsp_format = 'fallback',
      },
      format_on_save = function(bufnr)
        if vim.b[bufnr].disable_autoformat then
          return
        end
        return {
          timeout_ms = 1000,
        }
      end,
    },
    keys = {
      {
        '<leader>cf',
        function()
          require('conform').format({ async = true })
        end,
        mode = { 'n', 'x' },
        desc = 'Format buffer/selection',
      },
    },
  },
}
