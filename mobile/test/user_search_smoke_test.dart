import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/api/pulse_api.dart';
import 'package:pulse/screens/user_search_screen.dart';

void main() {
  testWidgets('UserSearchScreen renders search and clear buttons', (tester) async {
    final api = PulseApi();
    await tester.pumpWidget(
      ChangeNotifierProvider<PulseApi>.value(
        value: api,
        child: const MaterialApp(home: UserSearchScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final exception = tester.takeException();
    expect(exception, isNull, reason: 'build should not throw: $exception');
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
  });
}
