import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vimdroid/src/decoder/decoder_lock.dart';
import 'package:vimdroid/src/engine/vim_engine.dart';
import 'package:vimdroid/src/models/vim_mode.dart';
import 'package:vimdroid/src/ui/decoder_ring.dart';
import 'package:vimdroid/src/ui/editor_screen.dart';
import 'package:vimdroid/main.dart';

Future<void> _openByPinch(WidgetTester tester) async {
  final TestGesture a = await tester.startGesture(const Offset(160, 280), pointer: 1);
  final TestGesture b = await tester.startGesture(const Offset(200, 280), pointer: 2);
  await a.moveTo(const Offset(100, 280));
  await b.moveTo(const Offset(260, 280));
  await tester.pump();
  await a.up();
  await b.up();
  await tester.pump();
}

DecoderRingState _ring(WidgetTester tester) {
  return tester.state(find.byType(DecoderRing));
}

void main() {
  testWidgets('sliding wheel 1 updates wheel 2 options', (WidgetTester tester) async {
    await tester.pumpWidget(const VimdroidApp(enableRuntime: false));
    await tester.pump();
    await _openByPinch(tester);

    expect(find.byKey(const Key('decoder-lock')), findsOneWidget);
    expect(find.byKey(const Key('decoder-wheel-0')), findsOneWidget);
    expect(find.byKey(const Key('decoder-wheel-1')), findsOneWidget);

    final DecoderRingState ring = _ring(tester);
    expect(ring.decoderLock.itemAt(0).id, ':');
    expect(
      ring.decoderLock.wheels[1].map((WheelItem item) => item.id),
      contains('w'),
    );

    ring.slideWheel(0, ring.decoderLock.indexOfId(0, 'd'));
    await tester.pump();

    expect(ring.decoderLock.itemAt(0).id, 'd');
    expect(
      ring.decoderLock.wheels[1].map((WheelItem item) => item.id),
      containsAll(<String>['d', 'w', 'i', 'a']),
    );
    expect(find.byKey(const Key('decoder-wheel-1')), findsOneWidget);
  });

  testWidgets('sliding : w q ! executes :wq!', (WidgetTester tester) async {
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    int exits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: EditorScreen(
          enableRuntime: false,
          engine: engine,
          onExit: () async {
            exits += 1;
          },
        ),
      ),
    );
    await tester.pump();
    await _openByPinch(tester);

    final DecoderRingState ring = _ring(tester);
    ring.slideWheel(0, ring.decoderLock.indexOfId(0, ':'));
    await tester.pump();
    ring.slideWheel(1, ring.decoderLock.indexOfId(1, 'w'));
    await tester.pump();
    ring.slideWheel(2, ring.decoderLock.indexOfId(2, 'q'));
    await tester.pump();
    ring.slideWheel(3, ring.decoderLock.indexOfId(3, '!'));
    await tester.pump();

    expect(find.byKey(const Key('decoder-sequence')), findsOneWidget);
    expect(ring.decoderLock.sequence, ':wq!');

    await tester.tap(find.byKey(const Key('decoder-execute')));
    await tester.pump();
    await tester.pump();

    expect(exits, 1);
    expect(find.byKey(const Key('decoder-lock')), findsNothing);
  });

  testWidgets('sliding to i executes insert and opens the keyboard', (WidgetTester tester) async {
    final VimEngine engine = VimEngine(text: 'abc', path: 'note.txt');
    await tester.pumpWidget(
      MaterialApp(home: EditorScreen(enableRuntime: false, engine: engine)),
    );
    await tester.pump();
    await _openByPinch(tester);

    final DecoderRingState ring = _ring(tester);
    ring.slideWheel(0, ring.decoderLock.indexOfId(0, 'i'));
    await tester.pump();
    expect(ring.decoderLock.wheels, hasLength(1));
    expect(find.text('i  —  Insert before cursor'), findsWidgets);

    await tester.tap(find.byKey(const Key('decoder-execute')));
    await tester.pump();
    await tester.pump();

    final EditorScreenState screen = tester.state(find.byType(EditorScreen));
    expect(engine.mode, VimMode.insert);
    expect(engine.keyboardRequested, isTrue);
    expect(screen.imeFocus.hasFocus, isTrue);
  });

  testWidgets('executing :w writes without opening the keyboard', (WidgetTester tester) async {
    final VimEngine engine = VimEngine(text: 'hello', path: 'note.txt');
    await tester.pumpWidget(
      MaterialApp(home: EditorScreen(enableRuntime: false, engine: engine)),
    );
    await tester.pump();
    await _openByPinch(tester);

    final DecoderRingState ring = _ring(tester);
    ring.slideWheel(0, ring.decoderLock.indexOfId(0, ':'));
    await tester.pump();
    ring.slideWheel(1, ring.decoderLock.indexOfId(1, 'w'));
    await tester.pump();
    expect(ring.decoderLock.sequence, ':w');
    expect(find.text(':w  —  Write file'), findsWidgets);

    await tester.tap(find.byKey(const Key('decoder-execute')));
    await tester.pump();
    await tester.pump();

    final EditorScreenState screen = tester.state(find.byType(EditorScreen));
    expect(engine.mode, VimMode.normal);
    expect(engine.keyboardRequested, isFalse);
    expect(screen.imeFocus.hasFocus, isFalse);
  });

  testWidgets('sliding to cw enters insert and opens the keyboard', (WidgetTester tester) async {
    final VimEngine engine = VimEngine(text: 'hello world', path: 'note.txt');
    await tester.pumpWidget(
      MaterialApp(home: EditorScreen(enableRuntime: false, engine: engine)),
    );
    await tester.pump();
    await _openByPinch(tester);

    final DecoderRingState ring = _ring(tester);
    ring.slideWheel(0, ring.decoderLock.indexOfId(0, 'c'));
    await tester.pump();
    ring.slideWheel(1, ring.decoderLock.indexOfId(1, 'w'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('decoder-execute')));
    await tester.pump();
    await tester.pump();

    final EditorScreenState screen = tester.state(find.byType(EditorScreen));
    expect(engine.mode, VimMode.insert);
    expect(screen.imeFocus.hasFocus, isTrue);
  });

  testWidgets('open pinch places the decoder box at the focal point', (WidgetTester tester) async {
    await tester.pumpWidget(const VimdroidApp(enableRuntime: false));
    await tester.pump();
    await _openByPinch(tester);

    final Rect box = tester.getRect(find.byKey(const Key('decoder-lock')));
    final Size screen = tester.getSize(find.byType(MaterialApp));
    expect(box.left, greaterThanOrEqualTo(0));
    expect(box.top, greaterThanOrEqualTo(0));
    expect(box.right, lessThanOrEqualTo(screen.width));
    expect(box.bottom, lessThanOrEqualTo(screen.height));
    expect(box.center.dx, closeTo(180, 40));
    expect(box.center.dy, closeTo(280, 40));
  });

  testWidgets('dragging a drum cycles the centered command', (WidgetTester tester) async {
    await tester.pumpWidget(const VimdroidApp(enableRuntime: false));
    await tester.pump();
    await _openByPinch(tester);

    final DecoderRingState ring = _ring(tester);
    final String before = ring.decoderLock.itemAt(0).id;
    await tester.drag(find.byKey(const Key('decoder-wheel-0')), const Offset(0, -72));
    await tester.pumpAndSettle();
    expect(ring.decoderLock.itemAt(0).id, isNot(before));
  });
}
