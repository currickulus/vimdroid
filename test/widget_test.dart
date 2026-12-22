import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/main.dart';

void main() {
  testWidgets('vimdroid boots into the local editor', (WidgetTester tester) async {
    await tester.pumpWidget(const VimdroidApp(enableRuntime: false));
    await tester.pump();
    expect(find.text('vimdroid'), findsWidgets);
    expect(find.text('NORMAL'), findsOneWidget);
  });
}
