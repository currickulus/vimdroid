import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/models/vim_mode.dart';

void main() {
  test('motions and operators edit the buffer', () {
    final VimEngine engine = VimEngine(text: 'hello world', path: 'a.txt');
    engine.feed('dw');
    expect(engine.lines.first.trimLeft(), 'world');
    engine.feed('u');
    expect(engine.lines.first, 'hello world');
    engine.feed('<C-r>');
    expect(engine.lines.first.trimLeft(), 'world');
  });

  test('diw deletes the inner word', () {
    final VimEngine engine = VimEngine(text: 'hello world', path: 'a.txt');
    engine.feed('diw');
    expect(engine.lines.first, ' world');
  });

  test('search finds the next match with ignorecase', () {
    final VimEngine engine = VimEngine(text: 'Hello\nhello', path: 'a.txt');
    engine.feed('/hello<CR>');
    expect(engine.cursor.line, 1);
  });

  test(':wq requests save and quit', () {
    final VimEngine engine = VimEngine(text: 'x', path: 'a.txt');
    engine.feed(':wq<CR>');
    expect(engine.saveRequested, isTrue);
    expect(engine.quitRequested, isTrue);
  });

  test(':q refuses a modified buffer', () {
    final VimEngine engine = VimEngine(text: 'x', path: 'a.txt');
    engine.feed('x');
    engine.feed(':q<CR>');
    expect(engine.quitRequested, isFalse);
    expect(engine.message, VimEngine.e37);
    engine.feed(':q!<CR>');
    expect(engine.quitRequested, isTrue);
  });

  test(':q on a clean buffer requests quit', () {
    final VimEngine engine = VimEngine(text: 'x', path: 'a.txt');
    engine.feed(':q<CR>');
    expect(engine.quitRequested, isTrue);
  });

  test(':x and :x! request save and quit', () {
    final VimEngine engine = VimEngine(text: 'x', path: 'a.txt');
    engine.feed(':x<CR>');
    expect(engine.saveRequested, isTrue);
    expect(engine.quitRequested, isTrue);
    engine.quitRequested = false;
    engine.saveRequested = false;
    engine.feed(':x!<CR>');
    expect(engine.saveRequested, isTrue);
    expect(engine.quitRequested, isTrue);
    expect(engine.forceQuit, isTrue);
  });

  test('ZZ writes and quits, ZQ force-quits', () {
    final VimEngine dirty = VimEngine(text: 'ab', path: 'a.txt');
    dirty.feed('x');
    dirty.feed('ZZ');
    expect(dirty.saveRequested, isTrue);
    expect(dirty.quitRequested, isTrue);

    final VimEngine force = VimEngine(text: 'ab', path: 'a.txt');
    force.feed('x');
    force.feed('ZQ');
    expect(force.quitRequested, isTrue);
    expect(force.forceQuit, isTrue);
    expect(force.saveRequested, isFalse);
  });

  test(':qa refuses a modified buffer with E37', () {
    final VimEngine engine = VimEngine(text: 'x', path: 'a.txt');
    engine.feed('x');
    engine.feed(':qa<CR>');
    expect(engine.quitRequested, isFalse);
    expect(engine.message, VimEngine.e37);
    engine.feed(':qa!<CR>');
    expect(engine.quitRequested, isTrue);
  });

  test('visual line selection can yank', () {
    final VimEngine engine = VimEngine(text: 'one\ntwo', path: 'a.txt');
    engine.feed('Vy');
    expect(engine.unnamed.text, 'one');
    expect(engine.mode, VimMode.normal);
  });
}
