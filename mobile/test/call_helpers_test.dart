import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/api/call_manager.dart';
import 'package:pulse/screens/call_history_screen.dart';

void main() {
  test('formats call durations as mm:ss and h:mm:ss', () {
    expect(formatCallDuration(0), '00:00');
    expect(formatCallDuration(9), '00:09');
    expect(formatCallDuration(65), '01:05');
    expect(formatCallDuration(3661), '1:01:01');
    expect(formatCallDuration(-5), '00:00');
  });

  test('formats call history dates relative to today', () {
    final now = DateTime(2026, 12, 23, 15, 30);
    expect(
      formatCallHistoryDate(DateTime(2026, 12, 23, 9, 5).toIso8601String(), now: now),
      'Today · 09:05',
    );
    expect(
      formatCallHistoryDate(DateTime(2026, 12, 22, 23, 59).toIso8601String(), now: now),
      'Yesterday · 23:59',
    );
    expect(
      formatCallHistoryDate(DateTime(2026, 1, 2, 8, 0).toIso8601String(), now: now),
      'Jan 2 · 08:00',
    );
    expect(
      formatCallHistoryDate(DateTime(2025, 12, 31, 22, 15).toIso8601String(), now: now),
      'Dec 31, 2025 · 22:15',
    );
    expect(formatCallHistoryDate('not-a-date', now: now), 'Unknown date');
  });

  test('reads call user display names and handles', () {
    expect(
      callUserName({
        'username': 'kai',
        'profile': {'displayName': 'Kai Stone'},
      }),
      'Kai Stone',
    );
    expect(callUserName({'username': 'kai', 'profile': <String, dynamic>{}}), 'kai');
    expect(callUserHandle({'username': 'kai'}), '@kai');
    expect(callUserName(null), 'Pulse member');
  });

  test('maps call kinds to and from the API wire format', () {
    expect(callKindFromWire('VIDEO'), CallKind.video);
    expect(callKindFromWire(' video '), CallKind.video);
    expect(callKindFromWire('VOICE'), CallKind.voice);
    expect(callKindFromWire(null), CallKind.voice);
    expect(callKindFromWire('AUDIO'), CallKind.voice);
    expect(callKindFromWire(7), CallKind.voice);
    expect(callKindToWire(CallKind.video), 'VIDEO');
    expect(callKindToWire(CallKind.voice), 'VOICE');
  });

  test('formats voice and video call history outcomes honestly', () {
    expect(
      callHistoryOutcome({
        'status': 'ENDED',
        'direction': 'incoming',
        'durationSeconds': 75,
      }, kind: 'video').label,
      'Incoming video · 01:15',
    );
    expect(
      callHistoryOutcome({
        'status': 'ENDED',
        'direction': 'outgoing',
        'durationSeconds': 0,
      }, kind: 'video').label,
      'Outgoing video call',
    );
    expect(
      callHistoryOutcome({
        'status': 'MISSED',
        'direction': 'incoming',
        'isMissed': true,
      }, kind: 'video').label,
      'Missed video call',
    );
    expect(
      callHistoryOutcome({
        'status': 'REJECTED',
        'direction': 'incoming',
        'isMissed': true,
      }, kind: 'video').label,
      'Video call declined',
    );
    expect(
      callHistoryOutcome({
        'status': 'FAILED',
        'direction': 'outgoing',
      }, kind: 'video').label,
      'Video call failed',
    );
    // Voice history wording is unchanged by the video kind.
    expect(
      callHistoryOutcome({
        'status': 'ENDED',
        'direction': 'incoming',
        'durationSeconds': 75,
      }).label,
      'Incoming · 01:15',
    );
    expect(
      callHistoryOutcome({
        'status': 'MISSED',
        'direction': 'incoming',
        'isMissed': true,
      }).label,
      'Missed',
    );
    expect(
      callHistoryOutcome({
        'status': 'REJECTED',
        'direction': 'incoming',
        'isMissed': true,
      }).label,
      'Declined',
    );
    expect(
      callHistoryOutcome({
        'status': 'CANCELLED',
        'direction': 'incoming',
        'isMissed': true,
      }, kind: 'video').label,
      'Missed video call',
    );
  });
}
