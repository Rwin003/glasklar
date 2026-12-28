import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/features/book/data/curriculum_seeder.dart';
import 'package:deutschflow/features/vocab/data/dictionary_seeder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<List<String>> _loadLocalAssetPacks() async {
  return <String>[
    await File('assets/curriculum/menschen_a2_1.json').readAsString(),
    await File('assets/curriculum/menschen_a2_2.json').readAsString(),
  ];
}

Future<String> _loadLocalStarterDictionary() {
  return File('assets/dictionary/starter_a1_a2.json').readAsString();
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
      starterDictionaryLoader: _loadLocalStarterDictionary,
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('creates all v3 tables including dictionary_entries and FTS5 triggers', () async {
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
        DatabaseSchema.dictionaryEntriesTable,
        DatabaseSchema.dictionaryFtsTable,
        DatabaseSchema.studySessionsTable,
        DatabaseSchema.weeklyExamsTable,
        DatabaseSchema.weaknessesTable,
      ]),
    );

    final triggerRows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'trigger'",
    );
    final triggers = triggerRows.map((row) => row['name'] as String).toSet();
    expect(
      triggers,
      containsAll(<String>[
        'dictionary_entries_ai',
        'dictionary_entries_ad',
        'dictionary_entries_au',
      ]),
    );
  });

  test(
    'seeds Menschen A2.1/A2.2 and 300+ offline dictionary entries idempotently',
    () async {
      final db = await appDatabase.database;

      // Re-seed both curriculum and dictionary to verify idempotency.
      final packs = await _loadLocalAssetPacks();
      final starterJson = await _loadLocalStarterDictionary();
      expect(
        (await CurriculumSeeder.seedRawJsonPacks(db, packs)).isSuccess,
        isTrue,
      );
      await DictionarySeeder.seedStarterData(db, starterJson: starterJson);

      final books = await db.query(
        DatabaseSchema.booksTable,
        orderBy: 'sort_order ASC',
      );
      expect(books, hasLength(2));
      expect(books[0]['title'], 'Menschen A2.1');
      expect(books[1]['title'], 'Menschen A2.2');

      final lektions = await db.query(
        DatabaseSchema.lektionsTable,
        orderBy: 'number ASC',
      );
      expect(lektions, hasLength(24));

      final dictCount =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${DatabaseSchema.dictionaryEntriesTable}',
            ),
          ) ??
          0;
      expect(dictCount, greaterThanOrEqualTo(300));
    },
  );

  test('keeps external-content FTS5 in sync via triggers for umlauts and Persian', () async {
    final db = await appDatabase.database;

    await db.insert(DatabaseSchema.dictionaryEntriesTable, <String, Object?>{
      'word': 'Überraschung',
      'article': 'die',
      'plural': 'die Überraschungen',
      'verb_forms': null,
      'persian_meaning': 'شگفت‌زده شدن',
      'example_de': 'Was für eine schöne Überraschung!',
      'example_fa': 'چه غافلگیری زیبایی!',
      'source': 'ai_cache',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    final germanHits = await db.rawQuery(
      'SELECT e.word FROM ${DatabaseSchema.dictionaryFtsTable} f '
      'INNER JOIN ${DatabaseSchema.dictionaryEntriesTable} e ON e.id = f.rowid '
      'WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?',
      <Object?>['Öffnungszeiten*'],
    );
    expect(germanHits, hasLength(1));
    expect(germanHits.first['word'], 'Öffnungszeiten');

    final persianHits = await db.rawQuery(
      'SELECT e.word FROM ${DatabaseSchema.dictionaryFtsTable} f '
      'INNER JOIN ${DatabaseSchema.dictionaryEntriesTable} e ON e.id = f.rowid '
      'WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?',
      <Object?>['خیابان*'],
    );
    expect(persianHits, isNotEmpty);
    expect(persianHits.any((row) => row['word'] == 'Straße'), isTrue);

    final aiHits = await db.rawQuery(
      'SELECT e.word FROM ${DatabaseSchema.dictionaryFtsTable} f '
      'INNER JOIN ${DatabaseSchema.dictionaryEntriesTable} e ON e.id = f.rowid '
      'WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?',
      <Object?>['Überraschung*'],
    );
    expect(aiHits, hasLength(1));
  });

  test('v4 to v5 migration adds word_normalized column, index, and backfills existing rows', () async {
    final tempDir = await Directory.systemTemp.createTemp('glasklar_v4_v5_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbPath = p.join(tempDir.path, 'legacy_v4.db');

    final v4Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, _) async {
          await db.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_key TEXT UNIQUE,
                title TEXT NOT NULL,
                level TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0,
                is_active INTEGER NOT NULL DEFAULT 0
              )
            ''');
          await db.execute('''
              CREATE TABLE lektions (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                number INTEGER NOT NULL,
                title TEXT NOT NULL,
                grammar_topics_json TEXT NOT NULL,
                roleplay_scenario TEXT NOT NULL,
                is_completed INTEGER NOT NULL DEFAULT 0,
                UNIQUE(book_id, number)
              )
            ''');
          await db.execute('''
              CREATE TABLE book_vocab (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                lektion_id INTEGER NOT NULL,
                word TEXT NOT NULL,
                article TEXT,
                plural TEXT,
                verb_forms TEXT,
                persian_meaning TEXT NOT NULL,
                example_de TEXT,
                example_fa TEXT
              )
            ''');
          // v4 dictionary_entries WITHOUT word_normalized column.
          await db.execute('''
              CREATE TABLE dictionary_entries (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                word TEXT NOT NULL,
                article TEXT,
                plural TEXT,
                verb_forms TEXT,
                persian_meaning TEXT NOT NULL,
                example_de TEXT,
                example_fa TEXT,
                source TEXT NOT NULL DEFAULT 'starter',
                updated_at TEXT NOT NULL
              )
            ''');
          await db.insert('dictionary_entries', <String, Object?>{
            'word': 'Straße',
            'article': 'die',
            'persian_meaning': 'خیابان',
            'source': 'starter',
            'updated_at': '2026-12-01T00:00:00Z',
          });
          await db.insert('dictionary_entries', <String, Object?>{
            'word': 'Äpfel',
            'article': 'die',
            'persian_meaning': 'سیب‌ها',
            'source': 'starter',
            'updated_at': '2026-12-01T00:00:00Z',
          });
          await db.insert('dictionary_entries', <String, Object?>{
            'word': 'über',
            'persian_meaning': 'درباره / بالای',
            'source': 'starter',
            'updated_at': '2026-12-01T00:00:00Z',
          });
        },
      ),
    );
    await v4Db.close();

    final upgraded = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: dbPath,
      curriculumPackLoader: () async => const <String>[],
      starterDictionaryLoader: () async => '',
      enableFts5: false,
    );
    addTearDown(upgraded.close);

    final db = await upgraded.database;
    expect(upgraded.isFts5Available, isFalse);

    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );
    expect(
      indexes.map((row) => row['name']),
      contains('idx_dictionary_word_normalized'),
    );

    final rows = await db.query(
      DatabaseSchema.dictionaryEntriesTable,
      orderBy: 'id ASC',
    );
    final normalizedByWord = <String, String>{
      for (final row in rows)
        row['word'] as String: row['word_normalized'] as String,
    };
    expect(normalizedByWord['Straße'], 'strasse');
    expect(normalizedByWord['Äpfel'], 'apfel');
    expect(normalizedByWord['über'], 'uber');
  });
}
