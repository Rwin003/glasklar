import 'dart:convert';
import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/features/book/data/curriculum_repository_impl.dart';
import 'package:deutschflow/features/book/domain/entities/curriculum_book_pack.dart';
import 'package:deutschflow/features/book/domain/usecases/get_study_curriculum_context.dart';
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

  group('CurriculumBookPack parsing & validation', () {
    test('parses bundled Menschen A2.1 and A2.2 JSON packs cleanly', () async {
      final rawA21 = await File('assets/curriculum/menschen_a2_1.json')
          .readAsString();
      final rawA22 = await File('assets/curriculum/menschen_a2_2.json')
          .readAsString();

      final packA21 = CurriculumBookPack.parseJsonString(rawA21);
      final packA22 = CurriculumBookPack.parseJsonString(rawA22);

      expect(packA21.isSuccess, isTrue);
      expect(packA21.valueOrNull!.title, 'Menschen A2.1');
      expect(packA21.valueOrNull!.cefrLevel, 'A2.1');
      expect(packA21.valueOrNull!.lektions, hasLength(12));
      expect(packA21.valueOrNull!.lektions.first.number, 1);
      expect(packA21.valueOrNull!.lektions.last.number, 12);

      expect(packA22.isSuccess, isTrue);
      expect(packA22.valueOrNull!.title, 'Menschen A2.2');
      expect(packA22.valueOrNull!.cefrLevel, 'A2.2');
      expect(packA22.valueOrNull!.lektions, hasLength(12));
      expect(packA22.valueOrNull!.lektions.first.number, 13);
      expect(packA22.valueOrNull!.lektions.last.number, 24);
    });

    test('rejects unsupported schemaVersion', () {
      final raw = jsonEncode(<String, Object?>{
        'schemaVersion': 99,
        'bookKey': 'test',
        'title': 'Test B1',
        'cefrLevel': 'B1.1',
        'lektions': <Object?>[],
      });
      final result = CurriculumBookPack.parseJsonString(raw);
      expect(result.failureOrNull, isA<ValidationFailure>());
    });

    test('rejects invalid German article value in vocabulary', () {
      final raw = jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'bookKey': 'bad_article',
        'title': 'Bad Pack',
        'cefrLevel': 'B1.1',
        'lektions': <Map<String, Object?>>[
          <String, Object?>{
            'number': 1,
            'title': 'Start',
            'grammarTopics': <String>['Perfekt'],
            'roleplayScenario': '',
            'vocabulary': <Map<String, Object?>>[
              <String, Object?>{
                'word': 'Haus',
                'article': 'den',
                'persianMeaning': 'خانه',
              },
            ],
          },
        ],
      });
      final result = CurriculumBookPack.parseJsonString(raw);
      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(result.failureOrNull!.message, contains('invalid article'));
    });

    test('rejects duplicate Lektion numbers in a pack', () {
      final raw = jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'bookKey': 'dup_lektion',
        'title': 'Dup Pack',
        'cefrLevel': 'B1.1',
        'lektions': <Map<String, Object?>>[
          <String, Object?>{
            'number': 1,
            'title': 'One',
            'grammarTopics': <String>[],
            'vocabulary': <Object?>[],
          },
          <String, Object?>{
            'number': 1,
            'title': 'Duplicate',
            'grammarTopics': <String>[],
            'vocabulary': <Object?>[],
          },
        ],
      });
      final result = CurriculumBookPack.parseJsonString(raw);
      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(result.failureOrNull!.message, contains('Duplicate Lektion'));
    });
  });

  group('CurriculumRepository & GetStudyCurriculumContext', () {
    late AppDatabase appDatabase;
    late CurriculumRepositoryImpl repository;
    late GetStudyCurriculumContext useCase;

    setUp(() {
      appDatabase = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        pathOverride: inMemoryDatabasePath,
        curriculumPackLoader: _loadLocalAssetPacks,
      );
      repository = CurriculumRepositoryImpl(appDatabase);
      useCase = GetStudyCurriculumContext(repository);
    });

    tearDown(() async {
      await appDatabase.close();
    });

    test(
      'collects grammar & vocab up to current Lektion and mastered prior books',
      () async {
        final books = (await repository.getBooks()).valueOrNull!;
        final a21 = books.firstWhere((b) => b.bookKey == 'menschen_a2_1');
        final a22 = books.firstWhere((b) => b.bookKey == 'menschen_a2_2');

        // Mark all A2.1 Lektions completed and switch to A2.2
        final a21Lektions = (await repository.getLektionsForBook(a21.id))
            .valueOrNull!;
        for (final lektion in a21Lektions) {
          await repository.setLektionCompleted(
            lektionId: lektion.id,
            isCompleted: true,
          );
        }
        final firstA22Lektion = (await repository.setActiveBook(a22.id))
            .valueOrNull!;
        expect(firstA22Lektion, 13);

        // Request context at Lektion 14 of A2.2
        final contextResult = await useCase(currentLektionNumber: 14);
        expect(contextResult.isSuccess, isTrue);

        final ctx = contextResult.valueOrNull!;
        expect(ctx.activeBookTitle, 'Menschen A2.2');
        expect(ctx.cefrLevel, 'A2.2');
        expect(ctx.currentLektionNumber, 14);
        expect(ctx.masteredPriorBooks, contains('Menschen A2.1 (A2.1)'));
        // Includes L13 + L14 grammar topics, excludes L24 Futur I
        expect(ctx.grammarTopics.any((t) => t.contains('lassen')), isTrue);
        expect(ctx.grammarTopics.any((t) => t.contains('Futur I')), isFalse);
        // Includes L13+L14 vocabulary (12 words)
        expect(ctx.keyVocabulary, hasLength(12));
        expect(ctx.toPromptSummary(), contains('Menschen A2.2'));
      },
    );
  });
}
