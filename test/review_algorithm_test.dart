import 'package:flutter_test/flutter_test.dart';

import 'package:flash_recall/models/note.dart';
import 'package:flash_recall/services/review_algorithm.dart';

void main() {
  // Local (not UTC) times so the calendar-day midnight calculation matches
  // rateNote's DateTime(y, m, d) constructor on any host timezone.
  final now = DateTime(2026, 1, 1, 12);

  Note makeNote({int stage = 1, int totalQ = 0, int reviewCount = 0}) {
    return Note(
      id: 'n1',
      content: 'test',
      createdAt: now.subtract(const Duration(days: 30)),
      nextReviewAt: now.subtract(const Duration(hours: 1)),
      stage: stage,
      totalQ: totalQ,
      reviewCount: reviewCount,
    );
  }

  group('stage transitions', () {
    test('quality 5 raises stage by 2', () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 1), 5, now: now);
      expect(rated.stage, 3);
      expect(rated.totalQ, 5);
      expect(rated.reviewCount, 1);
      expect(rated.lastReviewedAt, now);
    });

    test('quality 3 keeps stage unchanged', () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 4), 3, now: now);
      expect(rated.stage, 4);
    });

    test('quality 1 lowers stage by 2, floored at 1', () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 2), 1, now: now);
      expect(rated.stage, 1);
    });

    test('stage is capped at 31', () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 30), 5, now: now);
      expect(rated.stage, 31);
    });

    test('quality is clamped to the 1-5 range', () {
      final high = ReviewAlgorithm.rateNote(makeNote(stage: 1), 9, now: now);
      expect(high.stage, 3); // treated as quality 5

      final low = ReviewAlgorithm.rateNote(makeNote(stage: 5), 0, now: now);
      expect(low.stage, 3); // 5 + 1 - 3 = 3, treated as quality 1
    });
  });

  group('interval calculation', () {
    test('stage 1 reviews after 1 day', () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 1), 3, now: now);
      expect(rated.stage, 1);
      expect(rated.nextReviewAt, now.add(const Duration(days: 1)));
    });

    test('default multiplier 2.0: stage 3 reviews after 4 days', () {
      final rated =
          ReviewAlgorithm.rateNote(makeNote(stage: 1), 5, now: now);
      expect(rated.stage, 3);
      expect(rated.nextReviewAt, now.add(const Duration(days: 4)));
    });

    test('custom multiplier 1.5: stage 3 reviews after 2 days (truncated)',
        () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 1), 5,
          growthMultiplier: 1.5, now: now);
      // 1.5^2 = 2.25 days, truncated to 2
      expect(rated.nextReviewAt, now.add(const Duration(days: 2)));
    });

    test('interval is capped at 3650 days', () {
      final rated =
          ReviewAlgorithm.rateNote(makeNote(stage: 30), 5, now: now);
      // stage 31 -> 2^30 days would overflow int64; capped instead
      expect(rated.nextReviewAt, now.add(const Duration(days: 3650)));
    });
  });

  group('calendar day mode', () {
    test('nextReviewAt is local midnight of the target date', () {
      final rated = ReviewAlgorithm.rateNote(makeNote(stage: 1), 5,
          useCalendarDay: true, now: now);
      // stage 3 -> 4 days -> 2026-01-05, midnight
      expect(rated.nextReviewAt, DateTime(2026, 1, 5));
      expect(rated.nextReviewAt.hour, 0);
      expect(rated.nextReviewAt.minute, 0);
    });
  });
}