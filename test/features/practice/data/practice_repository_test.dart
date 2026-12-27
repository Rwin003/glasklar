import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/features/practice/data/practice_repository_impl.dart';
import 'package:deutschflow/features/practice/domain/entities/roleplay_models.dart';
import 'package:deutschflow/features/practice/domain/entities/weekly_exam_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppDatabase appDatabase;
  late PracticeRepositoryImpl repository;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => <String>[
        await File('assets/curriculum/menschen_a2_1.json').readAsString(),
      ],
      starterDictionaryLoader: () async => '[]',
    );
    repository = PracticeRepositoryImpl(appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('persists weekly exams and computes averages accurately', () async {
    await repository.insertExam(
      const WeeklyExamRecord(
        date: '2026-12-20',
        upToLektion: 3,
        lesenScore: 80,
        hoerenScore: 70,
        schreibenScore: 75,
        sprechenScore: 65,
        detailsJson: '{}',
      ),
    );
    await repository.insertExam(
      const WeeklyExamRecord(
        date: '2026-12-27',
        upToLektion: 4,
        lesenScore: 90,
        hoerenScore: 80,
        schreibenScore: 85,
        sprechenScore: 85,
        detailsJson: '{}',
      ),
    );

    final recent = (await repository.getRecentExams()).valueOrNull!;
    expect(recent, hasLength(2));
    expect(recent.first.date, '2026-12-27');
    expect(recent.first.averageScore, 85.0);

    final chrono = (await repository.getAllExams()).valueOrNull!;
    expect(chrono.first.date, '2026-12-20');
  });

  test('upserts, ranks, and resolves recurring weaknesses', () async {
    final today = DateTime(2026, 12, 27);
    await repository.upsertWeaknesses(const <DetectedWeakness>[
      DetectedWeakness(tag: 'dativ-verben', descriptionFa: 'نکته ۱'),
      DetectedWeakness(tag: 'weil-wortstellung', descriptionFa: 'نکته ۲'),
    ], today: today);
    await repository.upsertWeaknesses(const <DetectedWeakness>[
      DetectedWeakness(tag: 'weil-wortstellung', descriptionFa: 'نکته ۲ جدید'),
    ], today: today);

    final ranked = (await repository.getRankedWeaknesses()).valueOrNull!;
    expect(ranked, hasLength(2));
    expect(ranked.first.tag, 'weil-wortstellung');
    expect(ranked.first.occurrenceCount, 2);
    expect(ranked.first.descriptionFa, 'نکته ۲ جدید');

    await repository.resolveWeakness(ranked.first.id);
    final afterResolve = (await repository.getRankedWeaknesses()).valueOrNull!;
    expect(afterResolve, hasLength(1));
    expect(afterResolve.first.tag, 'dativ-verben');
  });

  test(
    'imports suggested vocab into Leitner Box 1 without duplicates',
    () async {
      final today = DateTime(2026, 12, 27);
      const items = <SuggestedVocab>[
        SuggestedVocab(
          word: 'Quittung',
          article: 'die',
          persianMeaning: 'رسید خرید',
        ),
      ];

      final first = await repository.importSuggestedVocabToLeitner(
        items,
        today: today,
      );
      expect(first.valueOrNull!.addedCount, 1);
      expect(first.valueOrNull!.skippedCount, 0);

      final second = await repository.importSuggestedVocabToLeitner(
        items,
        today: today,
      );
      expect(second.valueOrNull!.addedCount, 0);
      expect(second.valueOrNull!.skippedCount, 1);
    },
  );
}
