import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vimdroid/src/engine/frame_builder.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/models/vim_mode.dart';
import 'package:vimdroid/src/ui/editor_screen.dart';

void main() {
  test('placeCursor clamps to the normal-mode column range', () {
    final VimEngine engine = VimEngine(text: 'abcd\nefgh', path: 'a.txt');
    engine.placeCursor(1, 9);
    expect(engine.cursor.line, 1);
    expect(engine.cursor.col, 3);
    expect(engine.mode, VimMode.normal);
    expect(engine.keyboardRequested, isFalse);
  });

  testWidgets('tap-to-place moves the cursor without entering insert', (WidgetTester tester) async {
    final VimEngine engine = VimEngine(text: 'abcd\nefgh\nijkl', path: 'note.txt');
    await tester.pumpWidget(
      MaterialApp(home: EditorScreen(enableRuntime: false, engine: engine)),
    );
    await tester.pump();

    final Rect grid = tester.getRect(find.byKey(const Key('editor-grid')));
    const double cellW = 8.4;
    const double cellH = 18;
    final int gutter = FrameBuilder.gutterWidth(engine);
    final Offset tap = Offset(
      grid.left + (gutter + 2) * cellW + 1,
      grid.top + 1 * cellH + 1,
    );
    await tester.tapAt(tap);
    await tester.pump();

    final EditorScreenState screen = tester.state(find.byType(EditorScreen));
    expect(engine.mode, VimMode.normal);
    expect(engine.keyboardRequested, isFalse);
    expect(screen.imeFocus.hasFocus, isFalse);
    expect(engine.cursor.line, 1);
    expect(engine.cursor.col, 2);
  });
}
