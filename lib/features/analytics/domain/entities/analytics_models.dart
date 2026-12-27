import '../../../practice/domain/entities/weekly_exam_models.dart';

/// Averaged or latest 4-skill percentages (`0..100`) plotted on the Radar Chart.
class SkillSnapshot {
  const SkillSnapshot({
    required this.lesen,
    required this.hoeren,
    required this.schreiben,
    required this.sprechen,
  });

  final double lesen;
  final double hoeren;
  final double schreiben;
  final double sprechen;

  static const SkillSnapshot zero = SkillSnapshot(
    lesen: 0,
    hoeren: 0,
    schreiben: 0,
    sprechen: 0,
  );
}

/// Daily study minutes broken down across all four study categories.
class DailyStudyBreakdown {
  const DailyStudyBreakdown({
    required this.dateIso,
    required this.dayLabel,
    required this.bookMinutes,
    required this.vocabMinutes,
    required this.speakingMinutes,
    required this.examMinutes,
  });

  final String dateIso;
  final String dayLabel;
  final double bookMinutes;
  final double vocabMinutes;
  final double speakingMinutes;
  final double examMinutes;

  double get totalMinutes =>
      bookMinutes + vocabMinutes + speakingMinutes + examMinutes;
}

/// Aggregated state rendered on the Analytics & Weakness Tracker screen.
class AnalyticsDashboardState {
  const AnalyticsDashboardState({
    required this.exams,
    required this.latestSkills,
    required this.averageSkills,
    required this.weeklyStudy,
    required this.weaknesses,
  });

  final List<WeeklyExamRecord> exams;
  final SkillSnapshot latestSkills;
  final SkillSnapshot averageSkills;
  final List<DailyStudyBreakdown> weeklyStudy;
  final List<WeaknessRecord> weaknesses;

  bool get hasStudyData => weeklyStudy.any((day) => day.totalMinutes > 0);
}
