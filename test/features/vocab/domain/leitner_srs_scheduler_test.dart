import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/features/book/data/curriculum_repository_impl.dart';
import 'package:deutschflow/features/vocab/data/leitner_repository_impl.dart';
import 'package:deutschflow/features/vocab/domain/entities/leitner_card.dart';
import 'package:deutschflow/features/vocab/domain/services/leitner_srs_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<List<String>> _loadLocalAssetPacks() async {
  return <String>[
    await File('assets/curriculum/menschen_a2_1.json').readAsString(),
    await File('assets/curriculum/menschen_a2_2.json').readAsString(),
  ];
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('LeitnerSrsScheduler', () {
    final today = DateTime(2026, 12, 27);

    LeitnerCard makeCard({int box = 1, String nextReviewDate = '2026-12-27'}) {
      return LeitnerCard(
        id: 1,
        word: 'Bahnhof',
        article: 'der',
        persianMeaning: 'ایستگاه قطار',
        box: box,
        nextReviewDate: nextReviewDate,
        createdAt: DateTime.utc(2026, 12, 20),
      );
    }

    test('maps boxes 1..5 to exact intervals 1d, 3d, 7d, 14d, 30d', () {
      expect(LeitnerSrsScheduler.intervalDaysForBox(1), 1);
      expect(LeitnerSrsScheduler.intervalDaysForBox(2), 3);
      expect(LeitnerSrsScheduler.intervalDaysForBox(3), 7);
      expect(LeitnerSrsScheduler.intervalDaysForBox(4), 14);
      expect(LeitnerSrsScheduler.intervalDaysForBox(5), 30);
    });

    test('promotes card on Known up to Box 5 with exact next dates', () {
      final b1ToB2 = LeitnerSrsScheduler.scheduleReview(
        card: makeCard(box: 1),
        known: true,
        today: today,
      );
      expect(b1ToB2.box, 2);
      expect(b1ToB2.nextReviewDate, '2026-12-30');

      final b2ToB3 = LeitnerSrsScheduler.scheduleReview(
        card: makeCard(box: 2),
        known: true,
        today: today,
      );
      expect(b2ToB3.box, 3);
      expect(b2ToB3.nextReviewDate, '2027-01-03');

      final b3ToB4 = LeitnerSrsScheduler.scheduleReview(
        card: makeCard(box: 3),
        known: true,
        today: today,
      );
      expect(b3ToB4.box, 4);
      expect(b3ToB4.nextReviewDate, '2027-01-10');

      final b4ToB5 = LeitnerSrsScheduler.scheduleReview(
        card: makeCard(box: 4),
        known: true,
        today: today,
      );
      expect(b4ToB5.box, 5);
      expect(b4ToB5.nextReviewDate, '2027-01-26');

      final b5Stay = LeitnerSrsScheduler.scheduleReview(
        card: makeCard(box: 5),
        known: true,
        today: today,
      );
      expect(b5Stay.box, 5);
      expect(b5Stay.nextReviewDate, '2027-01-26');
    });

    test('resets any box back to Box 1 (+1 day) on Again', () {
      for (var box = 1; box <= 5; box++) {
        final reset = LeitnerSrsScheduler.scheduleReview(
          card: makeCard(box: box),
          known: false,
          today: today,
        );
        expect(reset.box, 1);
        expect(reset.nextReviewDate, '2026-12-28');
      }
    });

    test('evaluates due status correctly', () {
      expect(
        LeitnerSrsScheduler.isDue(
          card: makeCard(nextReviewDate: '2026-12-26'),
          today: today,
        ),
        isTrue,
      );
      expect(
        LeitnerSrsScheduler.isDue(
          card: makeCard(nextReviewDate: '2026-12-27'),
          today: today,
        ),
        isTrue,
      );
      expect(
        LeitnerSrsScheduler.isDue(
          card: makeCard(nextReviewDate: '2026-12-28'),
          today: today,
        ),
        isFalse,
      );
    });
  });

  group('LeitnerRepositoryImpl duplicate-safe import & review', () {
    late AppDatabase appDatabase;
    late CurriculumRepositoryImpl curriculumRepo;
    late LeitnerRepositoryImpl leitnerRepo;

    setUp(() {
      appDatabase = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        pathOverride: inMemoryDatabasePath,
        curriculumPackLoader: _loadLocalAssetPacks,
      );
      curriculumRepo = CurriculumRepositoryImpl(appDatabase);
      leitnerRepo = LeitnerRepositoryImpl(appDatabase);
    });

    tearDown(() async {
      await appDatabase.close();
    });

    test(
      'imports Lektion vocab to Box 1 without duplicating on re-import',
      () async {
        final books = (await curriculumRepo.getBooks()).valueOrNull!;
        final lektions = (await curriculumRepo.getLektionsForBook(
          books.first.id,
        )).valueOrNull!;
        final lektion1 = lektions.first;
        final today = DateTime(2026, 12, 27);

        final firstImport = await leitnerRepo.importLektionVocab(
          lektionId: lektion1.id,
          today: today,
        );
        expect(firstImport.isSuccess, isTrue);
        expect(firstImport.valueOrNull!.addedCount, 6);
        expect(firstImport.valueOrNull!.skippedCount, 0);

        // Second import must skip all 6 existing cards.
        final secondImport = await leitnerRepo.importLektionVocab(
          lektionId: lektion1.id,
          today: today,
        );
        expect(secondImport.isSuccess, isTrue);
        expect(secondImport.valueOrNull!.addedCount, 0);
        expect(secondImport.valueOrNull!.skippedCount, 6);

        // Verify Box 1 has 6 due cards and review moves first card to Box 2.
        final due = (await leitnerRepo.getDueCards(todayIso: '2026-12-27'))
            .valueOrNull!;
        expect(due, hasLength(6));

        final reviewed = await leitnerRepo.applyReview(
          card: due.first,
          known: true,
          today: today,
        );
        expect(reviewed.valueOrNull!.box, 2);
        expect(reviewed.valueOrNull!.nextReviewDate, '2026-12-30');

        final summaries = (await leitnerRepo.getBoxSummaries('2026-12-27'))
            .valueOrNull!;
        expect(summaries[0].totalCount, 5);
        expect(summaries[0].dueCount, 5);
        expect(summaries[1].totalCount, 1);
        expect(summaries[1].dueCount, 0);
      },
    );
  });
}
