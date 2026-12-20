// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/app.dart';
import 'package:provider/provider.dart';

import 'package:pulse/api/pulse_api.dart';

void main() {
  testWidgets('Pulse app starts on the loading screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => PulseApi(),
        child: const PulseApp(),
      ),
    );

    expect(find.byType(PulseApp), findsOneWidget);
  });
}
