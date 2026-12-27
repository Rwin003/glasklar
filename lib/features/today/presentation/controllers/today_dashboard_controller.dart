import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/utils/date_utils.dart';
import '../../domain/entities/study_session.dart';
import 'study_timer_controller.dart';

/// Aggregated state powering the clean Today daily focus dashboard.
class TodayDashboardState {
  const TodayDashboardState({
    required this.todayLoggedSeconds,
    required this.dailyGoalMinutes,
    required this.streakDays,
    required this.dueLeitnerCount,
    required this.activeBook,
  });

  final int todayLoggedSeconds;
  final int dailyGoalMinutes;
  final int streakDays;
  final int dueLeitnerCount;
  final ActiveBookSummary activeBook;

  /// Progress fraction against [dailyGoalMinutes], clamped to `0.0–1.0`.
  double goalProgressWithExtra(int activeElapsedSeconds) {
    final targetSeconds = dailyGoalMinutes * 60;
    if (targetSeconds <= 0) {
      return 0;
    }
    final total = todayLoggedSeconds + activeElapsedSeconds;
    return (total / targetSeconds).clamp(0.0, 1.0);
  }
}

/// Loads all summary metrics for the Today tab from SQLite and preferences.
class TodayDashboardController extends AsyncNotifier<TodayDashboardState> {
  @override
  Future<TodayDashboardState> build() async {
    final prefs = ref.watch(preferencesServiceProvider);
    final repo = ref.watch(studySessionRepositoryProvider);
    final now = DateTime.now();
    final todayIso = AppDateUtils.formatIsoDate(now);
    final currentLektion = prefs.currentLektionNumber;

    final totalResult = await repo.getTotalSecondsForDate(todayIso);
    final datesResult = await repo.getDistinctStudyDates();
    final dueResult = await repo.getDueLeitnerCount(todayIso);
    final bookResult = await repo.getActiveBookSummary(currentLektion);

    final dates = datesResult.valueOrNull ?? <String>{};
    final streak = AppDateUtils.calculateStudyStreak(
      studyDateKeys: dates,
      today: now,
    );

    return TodayDashboardState(
      todayLoggedSeconds: totalResult.valueOrNull ?? 0,
      dailyGoalMinutes: prefs.dailyGoalMinutes,
      streakDays: streak,
      dueLeitnerCount: dueResult.valueOrNull ?? 0,
      activeBook:
          bookResult.valueOrNull ??
          const ActiveBookSummary(
            bookTitle: 'Menschen A2.1',
            bookLevel: 'A2.1',
            lektionNumber: 1,
            lektionTitle: 'Was für ein Mensch ist er?',
            completedCount: 0,
            totalCount: 12,
          ),
    );
  }
}

/// Riverpod provider for the Today dashboard summary metrics.
final todayDashboardProvider =
    AsyncNotifierProvider<TodayDashboardController, TodayDashboardState>(
      TodayDashboardController.new,
    );

/// Provides the ordered list of Lektions for the active book (used in Onboarding/Settings).
final activeBookLektionsProvider = FutureProvider<List<LektionSummary>>((
  ref,
) async {
  final result = await ref
      .watch(studySessionRepositoryProvider)
      .getActiveBookLektions();
  return result.valueOrNull ?? const <LektionSummary>[];
});

/// Provides the live indexed word count in `dictionary_fts`.
final dictionaryWordCountProvider = FutureProvider<int>((ref) async {
  final result = await ref
      .watch(studySessionRepositoryProvider)
      .getDictionaryWordCount();
  return result.valueOrNull ?? 0;
});
