import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/features/book/data/curriculum_seeder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<List<String>> _loadLocalAssetPacks() async {
  return <String>[
    await File('assets/curriculum/menschen_a2_1.json').readAsString(),
    await File('assets/curriculum/menschen_a2_2.json').readAsString(),
  ];
}

void main() {
  late AppDatabase appDatabase;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: _loadLocalAssetPacks,
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('creates all 8 tables including book_vocab and FTS5 dictionary', () async {
    final db = await appDatabase.database;
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type IN ('table', 'virtual table')",
    );
    final names = rows.map((row) => row['name'] as String).toSet();

    expect(
      names,
      containsAll(<String>[
        DatabaseSchema.booksTable,
        DatabaseSchema.lektionsTable,
        DatabaseSchema.bookVocabTable,
        DatabaseSchema.leitnerCardsTable,
        DatabaseSchema.dictionaryFtsTable,
        DatabaseSchema.studySessionsTable,
        DatabaseSchema.weeklyExamsTable,
        DatabaseSchema.weaknessesTable,
      ]),
    );
  });

  test('seeds Menschen A2.1 and A2.2 from JSON assets idempotently', () async {
    final db = await appDatabase.database;

    // Seed again to verify idempotency.
    final packs = await _loadLocalAssetPacks();
    final reseed = await CurriculumSeeder.seedRawJsonPacks(db, packs);
    expect(reseed.isSuccess, isTrue);

    final books = await db.query(
      DatabaseSchema.booksTable,
      orderBy: 'sort_order ASC',
    );
    expect(books, hasLength(2));
    expect(books[0]['title'], 'Menschen A2.1');
    expect(books[0]['level'], 'A2.1');
    expect(books[0]['is_active'], 1);
    expect(books[1]['title'], 'Menschen A2.2');
    expect(books[1]['level'], 'A2.2');
    expect(books[1]['is_active'], 0);

    final lektions = await db.query(
      DatabaseSchema.lektionsTable,
      orderBy: 'number ASC',
    );
    expect(lektions, hasLength(24));
    expect(lektions.first['number'], 1);
    expect(lektions.last['number'], 24);

    final vocabRows = await db.query(DatabaseSchema.bookVocabTable);
    expect(vocabRows.length, greaterThanOrEqualTo(144));
  });

  test('supports FTS5 MATCH queries for German umlauts and Persian', () async {
    final db = await appDatabase.database;

    await db.insert(DatabaseSchema.dictionaryFtsTable, <String, Object?>{
      'word': 'Öffnungszeiten',
      'article': 'die',
      'plural': 'die Öffnungszeiten',
      'verb_forms': '',
      'persian_meaning': 'ساعات کاری',
      'example_de': 'Die Öffnungszeiten sind von neun bis achtzehn Uhr.',
      'example_fa': 'ساعات کاری از ۹ تا ۱۸ است.',
      'source': 'seed',
    });

    await db.insert(DatabaseSchema.dictionaryFtsTable, <String, Object?>{
      'word': 'Straße',
      'article': 'die',
      'plural': 'die Straßen',
      'verb_forms': '',
      'persian_meaning': 'خیابان',
      'example_de': 'Die Straße ist sehr ruhig.',
      'example_fa': 'خیابان خیلی آرام است.',
      'source': 'seed',
    });

    final germanHits = await db.rawQuery(
      'SELECT word FROM ${DatabaseSchema.dictionaryFtsTable} '
      'WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?',
      <Object?>['Öffnungszeiten'],
    );
    expect(germanHits, hasLength(1));
    expect(germanHits.first['word'], 'Öffnungszeiten');

    final persianHits = await db.rawQuery(
      'SELECT word, persian_meaning FROM ${DatabaseSchema.dictionaryFtsTable} '
      'WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?',
      <Object?>['خیابان'],
    );
    expect(persianHits, hasLength(1));
    expect(persianHits.first['word'], 'Straße');
  });
}
