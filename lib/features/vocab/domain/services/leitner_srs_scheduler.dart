import 'dart:math' as math;

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/date_utils.dart';
import '../entities/leitner_card.dart';

/// Pure 5-box Leitner spaced-repetition scheduler.
///
/// Box intervals follow the standard DeutschFlow schedule:
/// - Box 1: 1 day
/// - Box 2: 3 days
/// - Box 3: 7 days
/// - Box 4: 14 days
/// - Box 5: 30 days
///
/// Swiping right (**Known**) promotes a card to `min(box + 1, 5)` and schedules
/// its next review `interval(newBox)` days after `today`. Swiping left
/// (**Again**) resets the card to Box 1 and schedules it for tomorrow (`+1d`).
abstract final class LeitnerSrsScheduler {
  /// Minimum and maximum Leitner box indices.
  static const int minBox = 1;
  static const int maxBox = 5;

  /// Returns the review interval in days for [box] (`1..5`).
  static int intervalDaysForBox(int box) {
    final clamped = box.clamp(minBox, maxBox);
    return AppConstants.leitnerBoxIntervalsDays[clamped] ?? 1;
  }

  /// Computes the next box index after a review outcome.
  static int nextBox({required int currentBox, required bool known}) {
    final safeCurrent = currentBox.clamp(minBox, maxBox);
    if (!known) {
      return minBox;
    }
    return math.min(safeCurrent + 1, maxBox);
  }

  /// Calculates the ISO-8601 `YYYY-MM-DD` next review date for [targetBox].
  static String nextReviewIsoDate({
    required int targetBox,
    required DateTime today,
  }) {
    final days = intervalDaysForBox(targetBox);
    final localMidnight = DateTime(today.year, today.month, today.day);
    final targetDate = DateTime(
      localMidnight.year,
      localMidnight.month,
      localMidnight.day + days,
    );
    return AppDateUtils.formatIsoDate(targetDate);
  }

  /// Applies a review decision (`known: true` or `false`) to [card] on [today].
  static LeitnerCard scheduleReview({
    required LeitnerCard card,
    required bool known,
    required DateTime today,
  }) {
    final updatedBox = nextBox(currentBox: card.box, known: known);
    final nextDate = nextReviewIsoDate(targetBox: updatedBox, today: today);
    return card.copyWith(box: updatedBox, nextReviewDate: nextDate);
  }

  /// Returns `true` when [card] is due on or before [today].
  static bool isDue({required LeitnerCard card, required DateTime today}) {
    final todayIso = AppDateUtils.formatIsoDate(today);
    return card.nextReviewDate.compareTo(todayIso) <= 0;
  }
}
