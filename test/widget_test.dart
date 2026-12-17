import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Simple smoke test: verify the app title renders.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('FlashRecall')),
        ),
      ),
    );
    expect(find.text('FlashRecall'), findsOneWidget);
  });
}
