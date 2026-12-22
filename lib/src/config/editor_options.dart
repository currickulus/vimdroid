/// Editor options mirrored from the user's `init.lua`.
class EditorOptions {
  const EditorOptions({
    this.number = true,
    this.relativenumber = true,
    this.tabstop = 4,
    this.shiftwidth = 4,
    this.expandtab = true,
    this.smartindent = true,
    this.wrap = false,
    this.swapfile = false,
    this.backup = false,
    this.undofile = true,
    this.hlsearch = false,
    this.incsearch = true,
    this.termguicolors = true,
    this.scrolloff = 8,
    this.signcolumn = 'yes',
    this.updatetime = 50,
    this.splitright = true,
    this.splitbelow = true,
    this.ignorecase = true,
    this.smartcase = true,
    this.cursorline = true,
    this.clipboard = 'unnamedplus',
    this.mapleader = ' ',
    this.maplocalleader = '\\',
    this.colorscheme = 'tokyonight',
    this.colorschemeStyle = 'night',
    this.completeopt = const ['menuone', 'noselect', 'popup'],
  });

  final bool number;
  final bool relativenumber;
  final int tabstop;
  final int shiftwidth;
  final bool expandtab;
  final bool smartindent;
  final bool wrap;
  final bool swapfile;
  final bool backup;
  final bool undofile;
  final bool hlsearch;
  final bool incsearch;
  final bool termguicolors;
  final int scrolloff;
  final String signcolumn;
  final int updatetime;
  final bool splitright;
  final bool splitbelow;
  final bool ignorecase;
  final bool smartcase;
  final bool cursorline;
  final String clipboard;
  final String mapleader;
  final String maplocalleader;
  final String colorscheme;
  final String colorschemeStyle;
  final List<String> completeopt;

  static const EditorOptions defaults = EditorOptions();

  String get indentUnit => expandtab ? ' ' * shiftwidth : '\t';

  bool caseSensitiveFor(String pattern) {
    if (!ignorecase) {
      return true;
    }
    if (smartcase && pattern.contains(RegExp('[A-Z]'))) {
      return true;
    }
    return false;
  }
}

/// Languages enabled by the user's treesitter `ensure_installed` list.
const List<String> kSupportedLanguages = <String>[
  'c',
  'cpp',
  'dart',
  'java',
  'python',
  'javascript',
  'typescript',
  'html',
  'css',
  'lua',
  'bash',
  'latex',
  'json',
  'markdown',
];

/// Plugin pins from the user's `lazy-lock.json`.
const Map<String, String> kLazyLockPins = <String, String>{
  'Comment.nvim': 'e30b7f2008e52442154b66f7c519bfd2f1e32acb',
  'LuaSnip': 'a62e1083a3cfe8b6b206e7d3d33a51091df25357',
  'cmp-buffer': 'b74fab3656eea9de20a9b8116afa3cfc4ec09657',
  'cmp-nvim-lsp': 'cbc7b02bb99fae35cb42f514762b89b5126651ef',
  'cmp-path': 'c642487086dbd9a93160e1679a1327be111cbc25',
  'cmp_luasnip': '98d9cb5c2c38532bd9bdb481067b20fea8f32e90',
  'lazy.nvim': '85c7ff3711b730b4030d03144f6db6375044ae82',
  'lualine.nvim': '131a558e13f9f28b15cd235557150ccb23f89286',
  'mason-lspconfig.nvim': '51feb0ada33d18f3c5c71ffb46005dbf8b33bef4',
  'mason.nvim': 'e54f5bf5f12c560da31c17eee5b3e1bd369f3ff9',
  'nvim-autopairs': '7b9923abad60b903ece7c52940e1321d39eccc79',
  'nvim-cmp': 'a1d504892f2bc56c2e79b65c6faded2fd21f3eca',
  'nvim-lspconfig': '451d4ef9abd4f0f08e379ef0d55d1c391b6125a7',
  'nvim-treesitter': '4916d6592ede8c07973490d9322f187e07dfefac',
  'plenary.nvim': '74b06c6c75e4eeb3108ec01852001636d85a932b',
  'telescope.nvim': 'a0bbec21143c7bc5f8bb02e0005fa0b982edc026',
  'tokyonight.nvim': 'cdc07ac78467a233fd62c493de29a17e0cf2b2b6',
  'vimtex': '97e11bd4f56d46a87f8593d6ccb27820e19c4ab0',
};
