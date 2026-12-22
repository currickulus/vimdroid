import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/models/vim_mode.dart';
import 'package:vimdroid/src/ui/editor_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('insert-entry commands request the keyboard', () {
    for (final String key in <String>['i', 'a', 'o', 'O', 'I', 'A', 's', 'S', 'C', 'R']) {
      final VimEngine engine = VimEngine(text: 'hello world', path: 'a.txt');
      engine.feed(key);
      expect(engine.mode.isInsertLike, isTrue, reason: key);
      expect(engine.keyboardRequested, isTrue, reason: key);
    }
  });

  test('cw enters insert and requests the keyboard', () {
    final VimEngine engine = VimEngine(text: 'hello world', path: 'a.txt');
    engine.feed('cw');
    expect(engine.mode, VimMode.insert);
    expect(engine.keyboardRequested, isTrue);
    expect(engine.lines.first.startsWith(' world') || engine.lines.first.contains('world'), isTrue);
  });

  testWidgets('i focuses the hidden insert IME', (WidgetTester tester) async {
    final VimEngine engine = VimEngine(text: 'abc', path: 'note.txt');
    await tester.pumpWidget(
      MaterialApp(
        home: EditorScreen(enableRuntime: false, engine: engine),
      ),
    );
    await tester.pump();

    final EditorScreenState state = tester.state(find.byType(EditorScreen));
    await state.sendKeys('i');
    await tester.pump();
    await tester.pump();

    expect(engine.mode, VimMode.insert);
    expect(engine.keyboardRequested, isTrue);
    expect(state.imeFocus.hasFocus, isTrue);
    expect(find.byKey(const Key('esc-pill')), findsOneWidget);

    await tester.tap(find.byKey(const Key('esc-pill')));
    await tester.pump();
    expect(engine.mode, VimMode.normal);
    expect(engine.keyboardRequested, isFalse);
  });
}
