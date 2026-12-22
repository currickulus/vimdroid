import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/config/editor_options.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/languages/filetype.dart';
import 'package:vimdroid/src/languages/syntax.dart';
import 'package:vimdroid/src/theme/tokyonight.dart';

void main() {
  test('detects every treesitter language from the user config', () {
    expect(kSupportedLanguages, containsAll(<String>[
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
    ]));
    expect(detectFiletype('main.c'), 'c');
    expect(detectFiletype('math.cpp'), 'cpp');
    expect(detectFiletype('lib/main.dart'), 'dart');
    expect(detectFiletype('App.java'), 'java');
    expect(detectFiletype('hello.py'), 'python');
    expect(detectFiletype('app.js'), 'javascript');
    expect(detectFiletype('app.ts'), 'typescript');
    expect(detectFiletype('index.html'), 'html');
    expect(detectFiletype('style.css'), 'css');
    expect(detectFiletype('plugin.lua'), 'lua');
    expect(detectFiletype('build.sh'), 'bash');
    expect(detectFiletype('notes.tex'), 'latex');
    expect(detectFiletype('config.json'), 'json');
    expect(detectFiletype('README.md'), 'markdown');
  });

  test('highlights keywords and comments', () {
    final List<SyntaxToken> py = highlightLine('def greet():  # hi', 'python');
    expect(py.any((SyntaxToken t) => t.kind == TokenKind.keyword), isTrue);
    expect(py.any((SyntaxToken t) => t.kind == TokenKind.comment), isTrue);

    final List<SyntaxToken> dart = highlightLine('void main() {', 'dart');
    expect(dart.any((SyntaxToken t) => t.kind == TokenKind.keyword), isTrue);

    expect(colorsForLine('int x = 1;', 'c').contains(TokyoNight.purple), isTrue);
  });

  test('gcc toggles comments for python and dart', () {
    final VimEngine py = VimEngine(text: 'print(1)', path: 'a.py');
    py.feed('gcc');
    expect(py.lines.first.startsWith('# '), isTrue);
    py.feed('gcc');
    expect(py.lines.first, 'print(1)');

    final VimEngine dart = VimEngine(text: 'void main() {}', path: 'a.dart');
    dart.feed('gcc');
    expect(dart.lines.first.startsWith('// '), isTrue);
  });

  test('autopairs close brackets in insert mode', () {
    final VimEngine engine = VimEngine(text: '', path: 'a.dart');
    engine.feed('i(');
    expect(engine.lines.first, '()');
    expect(engine.cursor.col, 1);
  });

  test('leader ff requests the file picker', () {
    final VimEngine engine = VimEngine(text: 'x', path: 'a.dart');
    engine.feed(' ff');
    expect(engine.uiRequest, UiRequest.findFiles);
  });
}
