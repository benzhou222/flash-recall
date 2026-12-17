import 'dart:math' as math;

import '../models/note.dart';

/// Spaced repetition algorithm based on stage system.
class ReviewAlgorithm {
  /// Maximum stage. With the cap on [maxIntervalDays] the stage range only
  /// affects ordering, not the scheduled interval.
  static const int maxStage = 31;

  /// Interval cap in days. Prevents Duration/int64 overflow at high stages
  /// (e.g. 2.0^30 days would wrap around to a bogus date).
  static const double maxIntervalDays = 3650;

  /// Rate a note after review (stage-based algorithm).
  ///
  /// [quality] is the user's self-assessment (1-5), clamped to that range:
  /// - 1: Completely forgotten
  /// - 2: Very vague memory
  /// - 3: Remembered part of it
  /// - 4: Remembered relatively easily
  /// - 5: Completely remembered, very easy
  ///
  /// [growthMultiplier] is the base multiplier for interval growth (default 2.0).
  ///   Interval formula: stage == 1 ? 1 : growthMultiplier^(stage-1),
  ///   capped at [maxIntervalDays].
  /// [useCalendarDay] if true, sets nextReviewAt to midnight of the target date;
  ///   otherwise uses a precise 24-hour offset from now.
  /// [now] overrides the reference time (for testing); defaults to now.
  static Note rateNote(Note note, int quality,
      {double growthMultiplier = 2.0,
      bool useCalendarDay = false,
      DateTime? now}) {
    final q = quality.clamp(1, 5);

    // New stage: max(1, currentStage + q - 3), clamped to [1, maxStage].
    final newStage = _clampStage(note.stage + q - 3);

    final newInterval = _calculateInterval(newStage, growthMultiplier);

    final newTotalQ = note.totalQ + q;
    final newReviewCount = note.reviewCount + 1;

    final reference = now ?? DateTime.now();
    var nextReview = reference.add(Duration(days: newInterval.toInt()));
    if (useCalendarDay) {
      // Set to midnight of the target date instead of precise 24h offset.
      nextReview = DateTime(nextReview.year, nextReview.month, nextReview.day);
    }

    return note.copyWith(
      stage: newStage,
      totalQ: newTotalQ,
      reviewCount: newReviewCount,
      lastReviewedAt: reference,
      nextReviewAt: nextReview,
    );
  }

  /// Clamp stage to valid range [1, maxStage]
  static int _clampStage(int stage) {
    if (stage < 1) return 1;
    if (stage > maxStage) return maxStage;
    return stage;
  }

  /// Calculate interval in days based on stage and growth multiplier.
  /// stage == 1 -> 1 day
  /// stage >= 2 -> growthMultiplier^(stage - 1) days, capped at maxIntervalDays.
  static double _calculateInterval(int stage, double growthMultiplier) {
    if (stage == 1) return 1.0;
    // Guard against a hand-edited import storing a non-positive multiplier
    // (0 would make the note due forever in a loop).
    final safeMultiplier = math.max(growthMultiplier, 1.0);
    final interval = math.pow(safeMultiplier, stage - 1).toDouble();
    return math.min(interval, maxIntervalDays);
  }
}