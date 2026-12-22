import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vimdroid/src/ui/open_pinch.dart';

void main() {
  testWidgets('open pinch reports the focal point', (WidgetTester tester) async {
    Offset? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenPinchDetector(
            onOpenPinch: (Offset focal) => opened = focal,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );

    final TestGesture a = await tester.startGesture(const Offset(180, 300), pointer: 1);
    final TestGesture b = await tester.startGesture(const Offset(220, 300), pointer: 2);
    await tester.pump();
    await a.moveTo(const Offset(120, 300));
    await b.moveTo(const Offset(280, 300));
    await tester.pump();

    expect(opened, isNotNull);
    expect(opened!.dx, inInclusiveRange(120, 280));
    expect(opened!.dy, closeTo(300, 1));

    await a.up();
    await b.up();
  });

  testWidgets('open pinch near the edge is clamped by the host', (WidgetTester tester) async {
    Offset? opened;
    const double radius = 140;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenPinchDetector(
            onOpenPinch: (Offset focal) {
              opened = clampFocalToViewport(focal, const Size(400, 800), radius);
            },
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );

    final TestGesture a = await tester.startGesture(const Offset(10, 20), pointer: 7);
    final TestGesture b = await tester.startGesture(const Offset(30, 20), pointer: 8);
    await a.moveTo(const Offset(0, 20));
    await b.moveTo(const Offset(50, 20));
    await tester.pump();

    expect(opened, isNotNull);
    expect(opened!.dx, greaterThanOrEqualTo(radius));
    expect(opened!.dy, greaterThanOrEqualTo(radius));

    await a.up();
    await b.up();
  });

  testWidgets('closing pinch dismisses an open ring', (WidgetTester tester) async {
    bool closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OpenPinchDetector(
            ringOpen: true,
            onOpenPinch: (_) {},
            onClosePinch: () => closed = true,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );

    final TestGesture a = await tester.startGesture(const Offset(100, 200), pointer: 3);
    final TestGesture b = await tester.startGesture(const Offset(220, 200), pointer: 4);
    await a.moveTo(const Offset(150, 200));
    await b.moveTo(const Offset(170, 200));
    await tester.pump();
    expect(closed, isTrue);
    await a.up();
    await b.up();
  });
}
