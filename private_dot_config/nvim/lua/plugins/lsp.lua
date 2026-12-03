-- Python coordination: pyright owns types/hover/definition, ruff owns lint+format.

local servers = {
  'lua_ls',
  'pyright',
  'ruff',
  'bashls',
  'jsonls',
  'yamlls',
  'tinymist',
}

-- External formatters managed via Mason (`shfmt` is provided by system package).
local tools = {
  'stylua',
  'goimports',
  'prettier',
  'prettierd',
}

local mason_packages = vim.list_extend(vim.deepcopy(servers), tools)

local mason_prereqs = {
  { bin = 'npm', used_by = 'pyright/bashls/jsonls/yamlls/prettier/prettierd' },
  { bin = 'go', used_by = 'goimports' },
}

local ruff_disable_caps = {
  'hoverProvider',
  'definitionProvider',
  'typeDefinitionProvider',
  'referencesProvider',
  'implementationProvider',
}

return {
  {
    'mason-org/mason.nvim',
    lazy = false,
    keys = {
      {
        '<leader>mi',
        '<cmd>MasonInstallConfigured<cr>',
        desc = 'Install configured Mason tools',
      },
    },
    config = function()
      require('mason').setup()
      vim.api.nvim_create_user_command('MasonInstallConfigured', function(opts)
        local missing = {}
        for _, req in ipairs(mason_prereqs) do
          if vim.fn.executable(req.bin) ~= 1 then
            table.insert(missing, ('%s (%s)'):format(req.bin, req.used_by))
          end
        end
        if #missing > 0 then
          local msg = '[mason] Missing required external tools: ' .. table.concat(missing, ', ')
          if not opts.bang then
            vim.notify(
              msg .. '. Install them first, or run :MasonInstallConfigured! to install the rest.',
              vim.log.levels.ERROR
            )
            return
          end
          vim.notify(msg .. ' (continuing due to !).', vim.log.levels.WARN)
        end
        vim.cmd('MasonToolsInstall')
      end, {
        bang = true,
        desc = 'Install configured Mason tools and LSP servers',
      })
    end,
  },

  {
    'WhoIsSethDaniel/mason-tool-installer.nvim',
    dependencies = {
      'mason-org/mason.nvim',
      'mason-org/mason-lspconfig.nvim',
    },
    cmd = {
      'MasonToolsInstall',
      'MasonToolsInstallSync',
      'MasonToolsUpdate',
      'MasonToolsUpdateSync',
      'MasonToolsClean',
    },
    opts = {
      ensure_installed = mason_packages,
      auto_update = false,
      run_on_start = false,
    },
  },

  {
    'neovim/nvim-lspconfig',
    event = { 'BufReadPre', 'BufNewFile' },
    config = function()
      vim.lsp.config('lua_ls', {
        settings = {
          Lua = {
            workspace = {
              checkThirdParty = false,
            },
            telemetry = {
              enable = false,
            },
          },
        },
      })

      vim.lsp.config('pyright', {
        settings = {
          pyright = {
            disableOrganizeImports = true,
            disableTaggedHints = true,
          },
        },
      })

      -- Do not hardcode `lineLength` here so Ruff LSP and Conform CLI `ruff_format`
      -- stay aligned at Ruff's 88 default and defer to `pyproject.toml`/`ruff.toml`.
      vim.lsp.config('ruff', {
        init_options = {
          settings = {
            fixAll = true,
            organizeImports = true,
            lint = { enable = true, preview = false },
            format = { preview = false },
            codeAction = {
              disableRuleComment = { enable = true },
              fixViolation = { enable = true },
            },
          },
        },
        on_attach = function(client)
          for _, cap in ipairs(ruff_disable_caps) do
            client.server_capabilities[cap] = false
          end
        end,
      })

      local group = vim.api.nvim_create_augroup('UserLspAttach', { clear = true })
      vim.api.nvim_create_autocmd('LspAttach', {
        group = group,
        callback = function(ev)
          local client = vim.lsp.get_client_by_id(ev.data.client_id)
          if not client then
            return
          end

          if client:supports_method('textDocument/completion') then
            vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
          end

          local map = function(lhs, rhs, desc)
            vim.keymap.set('n', lhs, rhs, { buffer = ev.buf, silent = true, desc = desc })
          end

          if client:supports_method('textDocument/definition') then
            map('gd', vim.lsp.buf.definition, 'Go to definition')
          end
          if client:supports_method('textDocument/declaration') then
            map('gD', vim.lsp.buf.declaration, 'Go to declaration')
          end
        end,
      })
    end,
  },

  {
    'mason-org/mason-lspconfig.nvim',
    event = { 'BufReadPre', 'BufNewFile' },
    cmd = { 'LspInstall', 'LspUninstall' },
    dependencies = {
      'mason-org/mason.nvim',
      'neovim/nvim-lspconfig',
    },
    opts = {
      -- Installation is unified under mason-tool-installer.nvim (`:MasonInstallConfigured`).
      -- Note: `automatic_enable` only enables servers installed via Mason; system-installed
      -- LSP binaries outside Mason would require explicit `vim.lsp.enable()`.
      ensure_installed = {},
      automatic_enable = servers,
    },
  },
}
