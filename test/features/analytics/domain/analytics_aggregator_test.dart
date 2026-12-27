import 'package:deutschflow/features/analytics/domain/services/analytics_aggregator.dart';
import 'package:deutschflow/features/practice/domain/entities/weekly_exam_models.dart';
import 'package:deutschflow/features/today/domain/entities/study_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('computeSkillAverages handles empty and populated exams', () {
    final empty = AnalyticsAggregator.computeSkillAverages(
      const <WeeklyExamRecord>[],
    );
    expect(empty.lesen, 0);
    expect(empty.sprechen, 0);

    final avg = AnalyticsAggregator.computeSkillAverages(
      const <WeeklyExamRecord>[
        WeeklyExamRecord(
          date: '2026-12-20',
          upToLektion: 3,
          lesenScore: 70,
          hoerenScore: 60,
          schreibenScore: 80,
          sprechenScore: 50,
          detailsJson: '{}',
        ),
        WeeklyExamRecord(
          date: '2026-12-27',
          upToLektion: 4,
          lesenScore: 90,
          hoerenScore: 80,
          schreibenScore: 60,
          sprechenScore: 70,
          detailsJson: '{}',
        ),
      ],
    );
    expect(avg.lesen, 80);
    expect(avg.hoeren, 70);
    expect(avg.schreiben, 70);
    expect(avg.sprechen, 60);
  });

  test('buildLast7DaysBreakdown groups by category and ignores older rows', () {
    final today = DateTime(2026, 12, 27);
    final sessions = <StudySession>[
      StudySession(
        date: '2026-12-27',
        startedAt: DateTime.utc(2026, 12, 27, 9),
        durationSeconds: 1800,
        category: StudyCategory.book,
      ),
      StudySession(
        date: '2026-12-27',
        startedAt: DateTime.utc(2026, 12, 27, 10),
        durationSeconds: 600,
        category: StudyCategory.vocab,
      ),
      StudySession(
        date: '2026-12-25',
        startedAt: DateTime.utc(2026, 12, 25, 11),
        durationSeconds: 900,
        category: StudyCategory.speaking,
      ),
      // 10 days ago — excluded from 7-day breakdown.
      StudySession(
        date: '2026-12-17',
        startedAt: DateTime.utc(2026, 12, 17, 11),
        durationSeconds: 3600,
        category: StudyCategory.exam,
      ),
    ];

    final days = AnalyticsAggregator.buildLast7DaysBreakdown(
      sessions: sessions,
      today: today,
    );
    expect(days, hasLength(7));
    expect(days.first.dateIso, '2026-12-21');
    expect(days.last.dateIso, '2026-12-27');
    expect(days.last.bookMinutes, 30);
    expect(days.last.vocabMinutes, 10);
    expect(days.last.totalMinutes, 40);

    final dec25 = days.firstWhere((d) => d.dateIso == '2026-12-25');
    expect(dec25.speakingMinutes, 15);
    expect(days.fold<double>(0, (s, d) => s + d.examMinutes), 0);
  });
}
