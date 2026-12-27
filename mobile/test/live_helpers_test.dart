import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/widgets/live_widgets.dart';

void main() {
  group('liveStartedLabel', () {
    final now = DateTime(2026, 12, 27, 12, 0);

    test('formats recent, hour and day ranges', () {
      expect(liveStartedLabel(now.subtract(const Duration(seconds: 20)).toIso8601String(), now: now), 'just started');
      expect(liveStartedLabel(now.subtract(const Duration(minutes: 5)).toIso8601String(), now: now), '5m ago');
      expect(liveStartedLabel(now.subtract(const Duration(hours: 3)).toIso8601String(), now: now), '3h ago');
      expect(liveStartedLabel(now.subtract(const Duration(days: 2)).toIso8601String(), now: now), '2d ago');
    });

    test('handles future, missing and invalid timestamps honestly', () {
      expect(liveStartedLabel(now.add(const Duration(minutes: 2)).toIso8601String(), now: now), 'just started');
      expect(liveStartedLabel(null, now: now), '');
      expect(liveStartedLabel('not-a-date', now: now), '');
    });

    test('works with UTC ISO timestamps', () {
      final started = now.toUtc().subtract(const Duration(minutes: 9));
      expect(liveStartedLabel(started.toIso8601String(), now: now), '9m ago');
    });
  });

  group('liveElapsedLabel', () {
    final now = DateTime(2026, 12, 27, 12, 0);
    final started = DateTime(2026, 12, 27, 11, 47, 56);

    test('formats mm:ss and h:mm:ss', () {
      expect(liveElapsedLabel(started.toIso8601String(), now: now), '12:04');
      expect(liveElapsedLabel(DateTime(2026, 12, 27, 10, 57, 51).toIso8601String(), now: now), '1:02:09');
    });

    test('clamps negative or invalid values to zero', () {
      expect(liveElapsedLabel(now.add(const Duration(minutes: 3)).toIso8601String(), now: now), '00:00');
      expect(liveElapsedLabel(null, now: now), '00:00');
      expect(liveElapsedLabel('nope', now: now), '00:00');
    });
  });

  test('liveHostName falls back from display name to username to Host', () {
    expect(liveHostName({'host': {'displayName': 'Nova', 'username': 'nova'}}), 'Nova');
    expect(liveHostName({'host': {'displayName': '  ', 'username': 'nova'}}), 'nova');
    expect(liveHostName({}), 'Host');
  });

  test('live categories have distinct colours and icons', () {
    final colors = liveCategories.map(liveCategoryColor).toSet();
    final icons = liveCategories.map(liveCategoryIcon).toSet();
    expect(colors.length, liveCategories.length);
    expect(icons.length, liveCategories.length);
    expect(liveCategories, contains('Chat'));
  });

  group('LiveGiftEffect', () {
    Map<String, dynamic> event({required bool animated, required int price}) => {
          'roomId': 'r1',
          'sendId': 's1',
          'gift': {
            'code': 'rose',
            'name': 'Rose',
            'category': 'popular',
            'emoji': '🌹',
            'icon': null,
            'priceCoins': price,
            'animated': animated,
          },
          'sender': {'id': 'u1', 'displayName': 'Nova', 'username': 'nova'},
          'recipient': {'id': 'u2', 'displayName': 'Kai', 'username': 'kai'},
          'createdAt': '2026-12-27T12:00:00.000Z',
        };

    testWidgets('plays a 1-coin gift banner and finishes', (tester) async {
      var finished = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveGiftEffect(
              event: event(animated: false, price: 1),
              onFinished: () => finished++,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Nova sent Rose'), findsOneWidget);
      expect(find.text('1 coin'), findsOneWidget);
      expect(find.text('FULL-SCREEN GIFT'), findsNothing);
      expect(finished, 0);

      await tester.pump(const Duration(milliseconds: 2300));
      expect(finished, 1);
    });

    testWidgets('shows the full-screen animated treatment for bigger gifts', (tester) async {
      var finished = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveGiftEffect(
              event: event(animated: true, price: 500),
              onFinished: () => finished++,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Nova sent Rose'), findsOneWidget);
      expect(find.text('500 coins'), findsOneWidget);
      expect(find.text('FULL-SCREEN GIFT'), findsOneWidget);
      expect(find.text('Animated'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 2700));
      expect(finished, 1);
    });
  });
}
