-- =============================================================================
-- ~/.config/nvim/init.lua
-- nvim 0.11+ | lazy.nvim | native vim.lsp.config API (no require('lspconfig'))
-- Languages: C, Dart, Java, Python, JavaScript, HTML, CSS + LaTeX (VimTeX)
-- =============================================================================

-- ---------------------------------------------------------------------------
-- GLOBALS (must be before lazy)
-- ---------------------------------------------------------------------------
vim.g.mapleader      = " "
vim.g.maplocalleader = "\\"

-- VimTeX
vim.g.tex_flavor             = "latex"
vim.g.vimtex_compiler_method = "latexmk"
vim.g.vimtex_quickfix_mode   = 0
vim.opt.clipboard = "unnamedplus"
-- Configure Okular
vim.g.vimtex_view_general_viewer  = "okular"
vim.g.vimtex_view_general_options = "--unique file:@pdf#src:@line@tex"

vim.g.vimtex_compiler_pdflatex = {
  build_dir  = "",
  callback   = 1,
  continuous = 0,
  executable = "pdflatex",
  options    = {
    "-verbose",
    "-file-line-error",
    "-synctex=1",
    "-interaction=nonstopmode",
  },
}

-- ---------------------------------------------------------------------------
-- OPTIONS
-- ---------------------------------------------------------------------------
local o = vim.opt
o.number         = true
o.relativenumber = true
o.tabstop        = 4
o.shiftwidth     = 4
o.expandtab      = true
o.smartindent    = true
o.wrap           = false
o.swapfile       = false
o.backup         = false
o.undofile       = true
o.undodir        = vim.fn.expand("~/.local/share/nvim/undo")
o.hlsearch       = false
o.incsearch      = true
o.termguicolors  = true
o.scrolloff      = 8
o.signcolumn     = "yes"
o.updatetime     = 50
o.splitright     = true
o.splitbelow     = true
o.ignorecase     = true
o.smartcase      = true
o.completeopt    = { "menuone", "noselect", "popup" }
o.cursorline     = true

-- ---------------------------------------------------------------------------
-- KEYMAPS
-- ---------------------------------------------------------------------------
local map = function(mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { silent = true, desc = desc })
end

-- Navigation
map("n", "<C-h>", "<C-w>h",  "Window left")
map("n", "<C-l>", "<C-w>l",  "Window right")
map("n", "<C-j>", "<C-w>j",  "Window down")
map("n", "<C-k>", "<C-w>k",  "Window up")

-- Move lines in visual mode
map("v", "J", ":m '>+1<CR>gv=gv", "Move line down")
map("v", "K", ":m '<-2<CR>gv=gv", "Move line up")

-- Keep cursor centred on search / join
map("n", "n",     "nzzzv",  "Next (centred)")
map("n", "N",     "Nzzzv",  "Prev (centred)")
map("n", "J",     "mzJ`z",  "Join (no jump)")

-- Paste without clobbering register
map("x", "<leader>p", '"_dP', "Paste (preserve reg)")

-- Yank to system clipboard
map({ "n", "v" }, "<leader>y", '"+y',  "Yank to clipboard")
map("n",          "<leader>Y", '"+Y',  "Yank line to clipboard")

-- QuickFix / LSP lists
map("n", "<leader>q", vim.diagnostic.setloclist, "Diagnostic list")
map("n", "[d", vim.diagnostic.goto_prev,         "Prev diagnostic")
map("n", "]d", vim.diagnostic.goto_next,         "Next diagnostic")
map("n", "<leader>d", vim.diagnostic.open_float, "Diagnostic float")

-- VimTeX
map("n", "<leader>ll", "<cmd>VimtexCompile<CR>",    "VimTeX compile")
map("n", "<leader>lv", "<cmd>VimtexView<CR>",       "VimTeX view")
map("n", "<leader>lc", "<cmd>VimtexClean<CR>",      "VimTeX clean")
map("n", "<leader>le", "<cmd>VimtexErrors<CR>",     "VimTeX errors")
map("n", "<leader>lt", "<cmd>VimtexTocToggle<CR>",  "VimTeX TOC")

-- ---------------------------------------------------------------------------
-- BOOTSTRAP lazy.nvim
-- ---------------------------------------------------------------------------
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local out = vim.fn.system({
    "git", "clone", "--filter=blob:none", "--branch=stable",
    "https://github.com/folke/lazy.nvim.git", lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- ---------------------------------------------------------------------------
-- PLUGINS
-- ---------------------------------------------------------------------------
require("lazy").setup({

  -- ── Colorscheme ────────────────────────────────────────────────────────
  {
    "folke/tokyonight.nvim",
    lazy  = false,
    priority = 1000,
    config = function()
      require("tokyonight").setup({ style = "night" })
      vim.cmd.colorscheme("tokyonight")
    end,
  },

  -- ── Treesitter ─────────────────────────────────────────────────────────
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    lazy  = false,   -- load immediately so the module is always available
    config = function()
      -- nvim-treesitter.configs is only present after the plugin loads;
      -- pcall guard prevents a hard crash on the very first install run.
      local ok, configs = pcall(require, "nvim-treesitter.configs")
      if not ok then return end
      configs.setup({
        ensure_installed = {
          "c", "cpp", "dart", "java", "python",
          "javascript", "typescript", "html", "css",
          "lua", "bash", "latex", "json", "markdown",
        },
        highlight    = { enable = true },
        indent       = { enable = true },
        auto_install = true,
      })
    end,
  },

  -- ── Mason (LSP installer) ───────────────────────────────────────────────
  {
    "williamboman/mason.nvim",
    cmd    = "Mason",
    config = function()
      require("mason").setup({
        ui = { border = "rounded" },
      })
    end,
  },

  -- ── mason-lspconfig bridge (auto-installs servers) ─────────────────────
  -- NOTE: only used for ensure_installed; we configure servers via vim.lsp.config
  {
    "williamboman/mason-lspconfig.nvim",
    dependencies = { "williamboman/mason.nvim" },
    config = function()
      require("mason-lspconfig").setup({
        ensure_installed = {
          "clangd",        -- C / C++
          "jdtls",         -- Java
          "pyright",       -- Python
          "ts_ls",         -- JS / TS
          "html",          -- HTML
          "cssls",         -- CSS
          "lua_ls",        -- Lua (for editing this file)
        },
        automatic_installation = true,
      })
    end,
  },

  -- ── nvim-lspconfig (provides server default configs only) ──────────────
  -- We use vim.lsp.config (0.11 API) but still need this for server
  -- capability definitions and filetypes.
  { "neovim/nvim-lspconfig", lazy = false },

  -- ── Completion ─────────────────────────────────────────────────────────
  {
    "hrsh7th/nvim-cmp",
    event = "InsertEnter",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "L3MON4D3/LuaSnip",
      "saadparwaiz1/cmp_luasnip",
    },
    config = function()
      local cmp     = require("cmp")
      local luasnip = require("luasnip")

      cmp.setup({
        snippet = {
          expand = function(args)
            luasnip.lsp_expand(args.body)
          end,
        },
        mapping = cmp.mapping.preset.insert({
          ["<C-b>"]     = cmp.mapping.scroll_docs(-4),
          ["<C-f>"]     = cmp.mapping.scroll_docs(4),
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<C-e>"]     = cmp.mapping.abort(),
          ["<CR>"]      = cmp.mapping.confirm({ select = true }),
          ["<Tab>"]     = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_next_item()
            elseif luasnip.expand_or_jumpable() then
              luasnip.expand_or_jump()
            else
              fallback()
            end
          end, { "i", "s" }),
          ["<S-Tab>"] = cmp.mapping(function(fallback)
            if cmp.visible() then
              cmp.select_prev_item()
            elseif luasnip.jumpable(-1) then
              luasnip.jump(-1)
            else
              fallback()
            end
          end, { "i", "s" }),
        }),
        sources = cmp.config.sources({
          { name = "nvim_lsp" },
          { name = "luasnip" },
          { name = "path" },
        }, {
          { name = "buffer" },
        }),
        formatting = {
          format = function(_, item)
            local icons = {
              Text = "󰉿", Method = "󰆧", Function = "󰊕", Constructor = "",
              Field = "󰜢", Variable = "󰀫", Class = "󰠱", Interface = "",
              Module = "", Property = "󰜢", Unit = "󰑭", Value = "󰎠",
              Enum = "", Keyword = "󰌋", Snippet = "", Color = "󰏘",
              File = "󰈙", Reference = "󰈇", Folder = "󰉋", EnumMember = "",
              Constant = "󰏿", Struct = "󰙅", Event = "", Operator = "󰆕",
              TypeParameter = "",
            }
            item.kind = string.format("%s %s", icons[item.kind] or "", item.kind)
            return item
          end,
        },
        window = {
          completion    = cmp.config.window.bordered(),
          documentation = cmp.config.window.bordered(),
        },
      })
    end,
  },
-- ── Telescope (fuzzy find) ─────────────────────────────────────────────
  {
    "nvim-telescope/telescope.nvim",
    tag          = "0.1.8",
    dependencies = { "nvim-lua/plenary.nvim" },
    cmd          = "Telescope",
    keys = {
      { "<leader>ff", "<cmd>Telescope find_files<CR>",  desc = "Find files" },
      { "<leader>fg", "<cmd>Telescope live_grep<CR>",   desc = "Live grep" },
      { "<leader>fb", "<cmd>Telescope buffers<CR>",     desc = "Buffers" },
      { "<leader>fh", "<cmd>Telescope help_tags<CR>",   desc = "Help" },
    },
    config = function()
      require("telescope").setup({
        defaults = { border = true },
      })
    end,
  },

  -- ── Statusline ─────────────────────────────────────────────────────────
  {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    config = function()
      require("lualine").setup({
        options = {
          theme           = "tokyonight",
          component_separators = "|",
          section_separators   = "",
        },
        sections = {
          lualine_c = { { "filename", path = 1 } },
        },
      })
    end,
  },

  -- ── Comment ────────────────────────────────────────────────────────────
  {
    "numToStr/Comment.nvim",
    keys = { "gc", "gb" },
    config = true,
  },

  -- ── Auto-pairs ─────────────────────────────────────────────────────────
  {
    "windwp/nvim-autopairs",
    event  = "InsertEnter",
    config = true,
  },
  -- ── VimTeX ────────────────────────────────────────────────────────────
  {
    "lervag/vimtex",
    lazy = false,
    ft   = { "tex", "latex", "plaintex" },
  },

}, {
  ui = { border = "rounded" },
  performance = {
    rtp = {
      disabled_plugins = { "gzip", "tarPlugin", "zipPlugin", "tutor" },
    },
  },
})

-- ---------------------------------------------------------------------------
-- LSP  (nvim 0.11 native API — no require('lspconfig') calls)
-- ---------------------------------------------------------------------------

-- Capabilities advertised to every server (includes nvim-cmp completion)
local capabilities = vim.lsp.protocol.make_client_capabilities()
local ok_cmp, cmp_lsp = pcall(require, "cmp_nvim_lsp")
if ok_cmp then
  capabilities = cmp_lsp.default_capabilities(capabilities)
end

-- Common on_attach: keymaps that only make sense when an LSP is active
local function on_attach(_, bufnr)
  local opts = { buffer = bufnr, silent = true }
  vim.keymap.set("n", "gd",         vim.lsp.buf.definition,      vim.tbl_extend("force", opts, { desc = "Go to definition" }))
  vim.keymap.set("n", "gD",         vim.lsp.buf.declaration,     vim.tbl_extend("force", opts, { desc = "Go to declaration" }))
  vim.keymap.set("n", "gi",         vim.lsp.buf.implementation,  vim.tbl_extend("force", opts, { desc = "Go to implementation" }))
  vim.keymap.set("n", "gr",         vim.lsp.buf.references,      vim.tbl_extend("force", opts, { desc = "References" }))
  vim.keymap.set("n", "K",          vim.lsp.buf.hover,           vim.tbl_extend("force", opts, { desc = "Hover docs" }))
  vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename,          vim.tbl_extend("force", opts, { desc = "Rename" }))
  vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action,     vim.tbl_extend("force", opts, { desc = "Code action" }))
  vim.keymap.set("n", "<leader>f",  function() vim.lsp.buf.format({ async = true }) end,
                                                                  vim.tbl_extend("force", opts, { desc = "Format" }))
end

-- Register every server via vim.lsp.config (0.11 API)
local servers = {
  -- C / C++
  clangd = {
    cmd = { "clangd", "--background-index", "--clang-tidy", "--completion-style=detailed" },
    filetypes = { "c", "cpp", "objc", "objcpp" },
  },
  -- Dart
  dartls = {
    cmd = { "dart", "language-server", "--protocol=lsp" },
    filetypes = { "dart" },
    settings = {
      dart = {
        completeFunctionCalls = true,
        showTodos             = true,
      },
    },
  },
  -- Java (jdtls needs a data directory per project)
  jdtls = {
    cmd = { "jdtls" },
    filetypes = { "java" },
    -- jdtls is opinionated; mason installs a wrapper script that handles the
    -- workspace data dir automatically. If you want per-project isolation,
    -- look into nvim-jdtls (drop-in replacement). This is enough for basics.
  },
  -- Python
  pyright = {
    cmd = { "pyright-langserver", "--stdio" },
    filetypes = { "python" },
    settings = {
      python = {
        analysis = {
          autoSearchPaths      = true,
          useLibraryCodeForTypes = true,
          diagnosticMode       = "workspace",
        },
      },
    },
  },
  -- JavaScript / TypeScript
  ts_ls = {
    cmd = { "typescript-language-server", "--stdio" },
    filetypes = {
      "javascript", "javascriptreact", "javascript.jsx",
      "typescript", "typescriptreact", "typescript.tsx",
    },
  },
  -- HTML
  html = {
    cmd = { "vscode-html-language-server", "--stdio" },
    filetypes = { "html" },
    init_options = {
      configurationSection = { "html", "css", "javascript" },
      embeddedLanguages    = { css = true, javascript = true },
    },
  },
  -- CSS
  cssls = {
    cmd = { "vscode-css-language-server", "--stdio" },
    filetypes = { "css", "scss", "less" },
  },
  -- Lua (for editing nvim config)
  lua_ls = {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    settings = {
      Lua = {
        runtime  = { version = "LuaJIT" },
        workspace = {
          checkThirdParty = false,
          library = vim.api.nvim_get_runtime_file("", true),
        },
        diagnostics = { globals = { "vim" } },
        telemetry   = { enable = false },
      },
    },
  },
}

for name, cfg in pairs(servers) do
  vim.lsp.config(name, vim.tbl_deep_extend("force", {
    capabilities = capabilities,
    on_attach    = on_attach,
  }, cfg))
  vim.lsp.enable(name)
end

-- Diagnostic display
vim.diagnostic.config({
  virtual_text   = { prefix = "●" },
  signs          = true,
  underline      = true,
  update_in_insert = false,
  severity_sort  = true,
  float = {
    border = "rounded",
    source = "always",
  },
})
