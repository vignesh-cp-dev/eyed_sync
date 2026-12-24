import 'package:app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

void main() {
  testWidgets('EyeD Sync screen builds with sync actions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const EyeDSyncApp());
    await tester.pump();

    expect(find.text('EyeD Sync'), findsOneWidget);
    expect(find.text('Log Taken'), findsOneWidget);
    expect(find.text('Sync Now'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
