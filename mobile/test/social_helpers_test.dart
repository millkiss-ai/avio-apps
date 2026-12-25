import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/widgets/social_widgets.dart';

void main() {
  group('socialRelativeTime', () {
    final now = DateTime(2026, 12, 25, 14, 30);

    test('formats recent timestamps in short relative units', () {
      expect(socialRelativeTime(now.subtract(const Duration(seconds: 10)), now: now), 'just now');
      expect(socialRelativeTime(now.add(const Duration(minutes: 2)), now: now), 'just now');
      expect(socialRelativeTime(now.subtract(const Duration(seconds: 44)), now: now), 'just now');
      expect(socialRelativeTime(now.subtract(const Duration(minutes: 5)), now: now), '5m');
      expect(socialRelativeTime(now.subtract(const Duration(minutes: 59)), now: now), '59m');
      expect(socialRelativeTime(now.subtract(const Duration(hours: 3)), now: now), '3h');
      expect(socialRelativeTime(now.subtract(const Duration(hours: 23)), now: now), '23h');
      expect(socialRelativeTime(now.subtract(const Duration(days: 2)), now: now), '2d');
      expect(socialRelativeTime(now.subtract(const Duration(days: 6)), now: now), '6d');
    });

    test('falls back to calendar dates for older posts', () {
      expect(socialRelativeTime(DateTime(2026, 12, 12, 9, 0), now: now), 'Dec 12');
      expect(socialRelativeTime(DateTime(2025, 1, 3, 9, 0), now: now), 'Jan 3, 2025');
      expect(socialRelativeTime('2026-12-12T09:00:00', now: now), 'Dec 12');
    });

    test('returns an empty string for missing or invalid timestamps', () {
      expect(socialRelativeTime(null, now: now), '');
      expect(socialRelativeTime('not-a-date', now: now), '');
      expect(socialRelativeTime(42, now: now), '');
    });
  });

  group('socialExtractHashtags', () {
    test('extracts distinct lowercase hashtags in order', () {
      expect(
        socialExtractHashtags('Morning run #Fitness #pulse #FITNESS and #trail_run'),
        ['fitness', 'pulse', 'trail_run'],
      );
    });

    test('ignores over-long hashtags and text without tags', () {
      final longTag = 'a' * 31;
      expect(socialExtractHashtags('hi #$longTag #ok'), ['ok']);
      expect(socialExtractHashtags('just plain text'), isEmpty);
    });
  });

  group('socialCollectHashtags', () {
    test('merges explicit tags with tags in text and captions', () {
      expect(
        socialCollectHashtags(
          ['#MorningRun', 'pulse'],
          ['Hello #world and #pulse', 'Caption #Trail #world'],
        ),
        ['morningrun', 'pulse', 'world', 'trail'],
      );
    });

    test('handles empty inputs and duplicate explicit tags', () {
      expect(socialCollectHashtags(const [], const []), isEmpty);
      expect(socialCollectHashtags(['#a', 'a', '#A'], const []), ['a']);
    });
  });

  group('normalizeSocialHashtag', () {
    test('strips leading hashes, lowercases and accepts token characters', () {
      expect(normalizeSocialHashtag('#Pulse_2026'), 'pulse_2026');
      expect(normalizeSocialHashtag('  ##trail9 '), 'trail9');
    });

    test('rejects invalid or empty tags', () {
      expect(normalizeSocialHashtag(''), isNull);
      expect(normalizeSocialHashtag('#'), isNull);
      expect(normalizeSocialHashtag('two words'), isNull);
      expect(normalizeSocialHashtag('bad-tag'), isNull);
      expect(normalizeSocialHashtag('a' * 31), isNull);
    });
  });

  test('socialAudienceLabel maps audience values honestly', () {
    expect(socialAudienceLabel('PUBLIC'), 'Everyone');
    expect(socialAudienceLabel('FOLLOWERS'), 'Followers');
    expect(socialAudienceLabel('PRIVATE'), 'Only me');
    expect(socialAudienceLabel(null), 'Everyone');
    expect(socialAudienceLabel('unknown'), 'Everyone');
  });

  test('socialInt reads numbers and numeric strings', () {
    expect(socialInt(7), 7);
    expect(socialInt(3.9), 3);
    expect(socialInt('12'), 12);
    expect(socialInt('oops', fallback: 5), 5);
    expect(socialInt(null, fallback: -1), -1);
  });
}
