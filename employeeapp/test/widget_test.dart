// This is a basic Flutter widget test.
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package.

// For information on how to use the package to perform Flutter tests, see
// https://flutter.dev/to/flutter-test

import 'package:flutter_test/flutter_test.dart';

import 'package:employeeapp/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ChakoraHubUnifiedApp());

    // Verify that the splash screen loads.
    expect(find.byType(ChakoraHubUnifiedApp), findsOneWidget);
  });
}
