import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/config/editor_options.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/theme/tokyonight.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('local engine mirrors init.lua options', () {
    const EditorOptions options = EditorOptions.defaults;
    expect(options.number, isTrue);
    expect(options.relativenumber, isTrue);
    expect(options.tabstop, 4);
    expect(options.shiftwidth, 4);
    expect(options.expandtab, isTrue);
    expect(options.smartindent, isTrue);
    expect(options.wrap, isFalse);
    expect(options.cursorline, isTrue);
    expect(options.ignorecase, isTrue);
    expect(options.smartcase, isTrue);
    expect(options.scrolloff, 8);
    expect(options.signcolumn, 'yes');
    expect(options.clipboard, 'unnamedplus');
    expect(options.mapleader, ' ');
    expect(options.colorscheme, 'tokyonight');
    expect(options.colorschemeStyle, 'night');
  });

  test('tokyonight night palette matches the colorscheme', () {
    expect(TokyoNight.bg.toARGB32(), 0xFF1A1B26);
    expect(TokyoNight.fg.toARGB32(), 0xFFC0CAF5);
    expect(TokyoNight.blue.toARGB32(), 0xFF7AA2F7);
    expect(TokyoNight.purple.toARGB32(), 0xFFBB9AF7);
    expect(TokyoNight.green.toARGB32(), 0xFF9ECE6A);
    expect(TokyoNight.red.toARGB32(), 0xFFF7768E);
    expect(TokyoNight.yellow.toARGB32(), 0xFFE0AF68);
    expect(TokyoNight.cursorLine.toARGB32(), 0xFF292E42);
  });

  test('bundled init.lua and lazy-lock.json match the user config', () async {
    final String init = await rootBundle.loadString('assets/nvim/init.lua');
    expect(init, contains('vim.g.mapleader      = " "'));
    expect(init, contains('o.tabstop        = 4'));
    expect(init, contains('o.relativenumber = true'));
    expect(init, contains('style = "night"'));
    expect(init, contains('"<leader>ff"'));
    expect(init, contains('"clangd"'));

    final String lock = await rootBundle.loadString('assets/nvim/lazy-lock.json');
    final Map<String, dynamic> decoded = jsonDecode(lock) as Map<String, dynamic>;
    expect(decoded.keys, containsAll(kLazyLockPins.keys));
    for (final MapEntry<String, String> pin in kLazyLockPins.entries) {
      final Map<String, dynamic> entry = decoded[pin.key]! as Map<String, dynamic>;
      expect(entry['commit'], pin.value);
    }
  });

  test('engine starts with mirrored options', () {
    final VimEngine engine = VimEngine(text: 'x');
    expect(engine.options.tabstop, 4);
    expect(engine.options.scrolloff, 8);
  });
}
