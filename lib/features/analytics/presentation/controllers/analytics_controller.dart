import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/date_utils.dart';
import '../../../practice/domain/entities/weekly_exam_models.dart';
import '../../../practice/presentation/controllers/practice_providers.dart';
import '../../../today/domain/entities/study_session.dart';
import '../../../today/presentation/controllers/study_timer_controller.dart';
import '../../domain/entities/analytics_models.dart';
import '../../domain/services/analytics_aggregator.dart';

/// Loads exam trends, 7-day study breakdowns, and ranked recurring weaknesses.
class AnalyticsController extends AsyncNotifier<AnalyticsDashboardState> {
  @override
  Future<AnalyticsDashboardState> build() async {
    final practiceRepo = ref.watch(practiceRepositoryProvider);
    final sessionRepo = ref.watch(studySessionRepositoryProvider);

    final today = DateTime.now();
    final startDay = DateTime(today.year, today.month, today.day - 6);
    final startIso = AppDateUtils.formatIsoDate(startDay);
    final endIso = AppDateUtils.formatIsoDate(today);

    final exams =
        (await practiceRepo.getAllExams()).valueOrNull ??
        const <WeeklyExamRecord>[];
    final sessions =
        (await sessionRepo.getSessionsForDateRange(
          startIso: startIso,
          endIso: endIso,
        )).valueOrNull ??
        const <StudySession>[];
    final weaknesses =
        (await practiceRepo.getRankedWeaknesses()).valueOrNull ??
        const <WeaknessRecord>[];

    return AnalyticsDashboardState(
      exams: exams,
      latestSkills: AnalyticsAggregator.latestSkillSnapshot(exams),
      averageSkills: AnalyticsAggregator.computeSkillAverages(exams),
      weeklyStudy: AnalyticsAggregator.buildLast7DaysBreakdown(
        sessions: sessions,
        today: today,
      ),
      weaknesses: weaknesses,
    );
  }

  /// Marks a recurring weakness as resolved and refreshes the list.
  Future<void> resolveWeakness(int weaknessId) async {
    await ref.read(practiceRepositoryProvider).resolveWeakness(weaknessId);
    ref.invalidate(rankedWeaknessesProvider);
    ref.invalidateSelf();
  }
}

/// Provider exposing aggregated Analytics & Weakness Tracker data.
final analyticsDashboardProvider =
    AsyncNotifierProvider<AnalyticsController, AnalyticsDashboardState>(
      AnalyticsController.new,
    );
