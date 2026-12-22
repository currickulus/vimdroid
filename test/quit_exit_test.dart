import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vimdroid/src/engine/quit_commands.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/ui/editor_screen.dart';

Future<EditorScreenState> _pumpEditor(
  WidgetTester tester, {
  required VimEngine engine,
  required Future<void> Function() onExit,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: EditorScreen(
        enableRuntime: false,
        engine: engine,
        onExit: onExit,
      ),
    ),
  );
  await tester.pump();
  return tester.state(find.byType(EditorScreen));
}

void main() {
  test('quit command detector covers ex and normal quit keys', () {
    expect(isQuitCommand(':q\r'), isTrue);
    expect(isQuitCommand(':q!'), isTrue);
    expect(isQuitCommand(':wq\r'), isTrue);
    expect(isQuitCommand(':wq!'), isTrue);
    expect(isQuitCommand(':x'), isTrue);
    expect(isQuitCommand(':x!'), isTrue);
    expect(isQuitCommand(':qa'), isTrue);
    expect(isQuitCommand(':qa!'), isTrue);
    expect(isQuitCommand('ZZ'), isTrue);
    expect(isQuitCommand('ZQ'), isTrue);
    expect(isQuitCommand(':w\r'), isFalse);
    expect(isQuitCommand('i'), isFalse);
  });

  testWidgets(':q on a clean buffer triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(':q<CR>');
    await tester.pump();

    expect(exits, 1);
    expect(engine.quitRequested, isFalse);
  });

  testWidgets(':q! triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    engine.feed('x');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(':q!<CR>');
    await tester.pump();

    expect(exits, 1);
  });

  testWidgets(':wq triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(':wq<CR>');
    await tester.pump();

    expect(exits, 1);
  });

  testWidgets(':wq! triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    engine.feed('x');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(':wq!<CR>');
    await tester.pump();

    expect(exits, 1);
  });

  testWidgets(':x triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(':x<CR>');
    await tester.pump();

    expect(exits, 1);
  });

  testWidgets(':q on a modified buffer shows E37 and does not exit', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    engine.feed('x');
    expect(engine.modified, isTrue);
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(':q<CR>');
    await tester.pump();

    expect(exits, 0);
    expect(engine.quitRequested, isFalse);
    expect(engine.message, VimEngine.e37);
    expect(find.text(VimEngine.e37), findsOneWidget);
    expect(screen.imeFocus.hasFocus, isFalse);
  });

  testWidgets('ZZ triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys('ZZ');
    await tester.pump();
    expect(exits, 1);
  });

  testWidgets('ZQ triggers the exit handler', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    engine.feed('x');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys('ZQ');
    await tester.pump();
    expect(exits, 1);
  });

  testWidgets('picker Close dismisses the overlay without exiting', (WidgetTester tester) async {
    int exits = 0;
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    final EditorScreenState screen = await _pumpEditor(
      tester,
      engine: engine,
      onExit: () async {
        exits += 1;
      },
    );

    await screen.sendKeys(' ff');
    await tester.pump();
    expect(find.byKey(const Key('picker-close')), findsOneWidget);

    await tester.tap(find.byKey(const Key('picker-close')));
    await tester.pump();

    expect(find.byKey(const Key('picker-close')), findsNothing);
    expect(exits, 0);
  });
}
