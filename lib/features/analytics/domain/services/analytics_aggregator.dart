import '../../../../core/utils/date_utils.dart';
import '../../../practice/domain/entities/weekly_exam_models.dart';
import '../../../today/domain/entities/study_session.dart';
import '../entities/analytics_models.dart';

/// Pure aggregation helpers powering Analytics charts and summary KPIs.
abstract final class AnalyticsAggregator {
  static const List<String> _weekdayLabels = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  /// Computes mean scores across all 4 skills from completed [exams].
  static SkillSnapshot computeSkillAverages(List<WeeklyExamRecord> exams) {
    if (exams.isEmpty) {
      return SkillSnapshot.zero;
    }
    double lesen = 0;
    double hoeren = 0;
    double schreiben = 0;
    double sprechen = 0;
    for (final exam in exams) {
      lesen += exam.lesenScore;
      hoeren += exam.hoerenScore;
      schreiben += exam.schreibenScore;
      sprechen += exam.sprechenScore;
    }
    final count = exams.length.toDouble();
    return SkillSnapshot(
      lesen: lesen / count,
      hoeren: hoeren / count,
      schreiben: schreiben / count,
      sprechen: sprechen / count,
    );
  }

  /// Extracts the latest exam's 4-skill scores, or zeros if no exams exist.
  static SkillSnapshot latestSkillSnapshot(List<WeeklyExamRecord> exams) {
    if (exams.isEmpty) {
      return SkillSnapshot.zero;
    }
    final last = exams.last;
    return SkillSnapshot(
      lesen: last.lesenScore.toDouble(),
      hoeren: last.hoerenScore.toDouble(),
      schreiben: last.schreibenScore.toDouble(),
      sprechen: last.sprechenScore.toDouble(),
    );
  }

  /// Builds a 7-day breakdown ending at [today] grouped by [StudyCategory].
  static List<DailyStudyBreakdown> buildLast7DaysBreakdown({
    required List<StudySession> sessions,
    required DateTime today,
  }) {
    final normalizedToday = DateTime(today.year, today.month, today.day);
    final days = List<DateTime>.generate(
      7,
      (index) => DateTime(
        normalizedToday.year,
        normalizedToday.month,
        normalizedToday.day - (6 - index),
      ),
    );

    final byDate = <String, Map<StudyCategory, double>>{};
    for (final day in days) {
      byDate[AppDateUtils.formatIsoDate(day)] = <StudyCategory, double>{
        StudyCategory.book: 0,
        StudyCategory.vocab: 0,
        StudyCategory.speaking: 0,
        StudyCategory.exam: 0,
      };
    }

    for (final session in sessions) {
      final bucket = byDate[session.date];
      if (bucket == null) {
        continue;
      }
      final minutes = session.durationSeconds / 60.0;
      bucket[session.category] = (bucket[session.category] ?? 0) + minutes;
    }

    return days.map((day) {
      final iso = AppDateUtils.formatIsoDate(day);
      final bucket = byDate[iso]!;
      return DailyStudyBreakdown(
        dateIso: iso,
        dayLabel: _weekdayLabels[day.weekday - 1],
        bookMinutes: bucket[StudyCategory.book] ?? 0,
        vocabMinutes: bucket[StudyCategory.vocab] ?? 0,
        speakingMinutes: bucket[StudyCategory.speaking] ?? 0,
        examMinutes: bucket[StudyCategory.exam] ?? 0,
      );
    }).toList();
  }
}
