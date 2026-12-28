import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/features/book/data/curriculum_repository_impl.dart';
import 'package:deutschflow/features/book/domain/entities/curriculum_book_pack.dart';
import 'package:deutschflow/features/book/domain/entities/pdf_lektion_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<List<String>> _loadA21Pack() async => <String>[
  await File('assets/curriculum/menschen_a2_1.json').readAsString(),
];

Future<String> _loadStarterDict() =>
    File('assets/dictionary/starter_a1_a2.json').readAsString();

Future<Set<String>> _booksColumns(Database db) async {
  final rows = await db.rawQuery(
    'PRAGMA table_info(${DatabaseSchema.booksTable})',
  );
  return rows
      .map((row) => (row['name'] as String? ?? '').toLowerCase())
      .toSet();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('createCustomBook succeeds on fresh v4 DB for standard, umlaut, Persian, and duplicate titles', () async {
    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: _loadA21Pack,
      starterDictionaryLoader: _loadStarterDict,
    );
    addTearDown(appDatabase.close);

    final repo = CurriculumRepositoryImpl(appDatabase);

    // Validation guards.
    expect(
      (await repo.createCustomBook(
        title: '   ',
        cefrLevel: 'B1.1',
      )).failureOrNull,
      isA<ValidationFailure>(),
    );
    expect(
      (await repo.createCustomBook(title: 'B1', cefrLevel: ' ')).failureOrNull,
      isA<ValidationFailure>(),
    );

    final titles = <String>[
      'Menschen B1.1',
      'Menschen B1.1',
      'Übungsbuch für Anfänger',
      'کتاب آلمانی سطح B1',
      'کتاب آلمانی سطح B1',
    ];
    final createdIds = <int>[];
    for (final title in titles) {
      final result = await repo.createCustomBook(
        title: title,
        cefrLevel: 'B1.1',
        setActive: true,
      );
      expect(result.isSuccess, isTrue, reason: 'Failed for "$title"');
      createdIds.add(result.valueOrNull!);
    }

    final books = (await repo.getBooks()).valueOrNull!;
    expect(books, hasLength(6)); // 1 seeded + 5 created

    final customBooks = books
        .where((book) => createdIds.contains(book.id))
        .toList();
    final keys = customBooks.map((book) => book.bookKey).toSet();
    expect(keys, hasLength(5));
    expect(keys.every((k) => k != null && k.isNotEmpty), isTrue);

    // Only the latest book is active when setActive: true.
    expect(books.where((book) => book.isActive), hasLength(1));
    expect(books.firstWhere((book) => book.isActive).id, createdIds.last);

    // Sort order increments cleanly.
    final orders = customBooks.map((book) => book.sortOrder).toList();
    for (var i = 1; i < orders.length; i++) {
      expect(orders[i], greaterThan(orders[i - 1]));
    }
  });

  test('PDF-import flow creates new book and saves extracted Lektion, vocab, FTS5, and Leitner card', () async {
    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: _loadA21Pack,
      starterDictionaryLoader: _loadStarterDict,
    );
    addTearDown(appDatabase.close);

    final repo = CurriculumRepositoryImpl(appDatabase);
    final bookResult = await repo.createCustomBook(
      title: 'Sicher! B2.1',
      cefrLevel: 'B2',
      setActive: true,
    );
    expect(bookResult.isSuccess, isTrue);
    final bookId = bookResult.valueOrNull!;

    final saved = await repo.saveExtractedLektion(
      bookId: bookId,
      lektion: const LektionPackEntry(
        number: 1,
        title: 'Freunde fürs Leben',
        grammarTopics: <String>['Verben mit Präpositionen'],
        roleplayScenario: 'Du sprichst über Freundschaft.',
        vocabulary: <VocabPackEntry>[
          VocabPackEntry(
            word: 'Gelassenheit',
            article: 'die',
            plural: null,
            persianMeaning: 'آرامش درونی و خونسردی',
            exampleDe: 'Sie bleibt auch im Stress voller Gelassenheit.',
            exampleFa: 'او حتی در استرس هم آرامش درونی خود را حفظ می‌کند.',
          ),
        ],
      ),
      conflictStrategy: LektionConflictStrategy.merge,
      addToLeitner: true,
      today: DateTime(2026, 12, 28),
    );
    expect(saved.isSuccess, isTrue);
    final summary = saved.valueOrNull!;
    expect(summary.savedVocabCount, 1);
    expect(summary.dictionaryAddedCount, 1);
    expect(summary.leitnerAddedCount, 1);

    final db = await appDatabase.database;
    final ftsHits = await db.rawQuery(
      'SELECT e.word FROM ${DatabaseSchema.dictionaryFtsTable} f '
      'INNER JOIN ${DatabaseSchema.dictionaryEntriesTable} e ON e.id = f.rowid '
      'WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?',
      <Object?>['Gelassenheit*'],
    );
    expect(ftsHits, hasLength(1));
  });

  test('migrates authentic Phase 1 v1 DB to v4 preserving data and allowing createCustomBook', () async {
    final tempDir = await Directory.systemTemp.createTemp('glasklar_v1_mig_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbPath = p.join(tempDir.path, 'legacy_v1.db');

    // Create an authentic v1 database (no book_key, no sort_order, no book_vocab).
    final v1Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                level TEXT NOT NULL,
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
              CREATE TABLE leitner_cards (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                word TEXT NOT NULL,
                article TEXT,
                plural TEXT,
                verb_forms TEXT,
                persian_meaning TEXT NOT NULL,
                example_de TEXT,
                example_fa TEXT,
                lektion_id INTEGER,
                box INTEGER NOT NULL DEFAULT 1,
                next_review_date TEXT NOT NULL,
                created_at TEXT NOT NULL
              )
            ''');
          await db.execute('''
              CREATE VIRTUAL TABLE dictionary_fts USING fts5(
                word, article, plural, verb_forms, persian_meaning,
                example_de, example_fa, source
              )
            ''');
          await db.insert('books', <String, Object?>{
            'title': 'Menschen A2.1',
            'level': 'A2.1',
            'is_active': 1,
          });
          await db.insert('lektions', <String, Object?>{
            'book_id': 1,
            'number': 1,
            'title': 'Alte Lektion 1',
            'grammar_topics_json': '["Perfekt"]',
            'roleplay_scenario': 'Hallo',
            'is_completed': 1,
          });
          await db.insert('leitner_cards', <String, Object?>{
            'word': 'Brücke',
            'article': 'die',
            'persian_meaning': 'پل',
            'lektion_id': 1,
            'box': 3,
            'next_review_date': '2027-01-10',
            'created_at': '2026-12-01T00:00:00Z',
          });
          await db.insert('dictionary_fts', <String, Object?>{
            'word': 'Brücke',
            'article': 'die',
            'persian_meaning': 'پل',
            'source': 'starter',
          });
        },
      ),
    );
    await v1Db.close();

    // Reopen via AppDatabase (v4) and verify migration + data preservation.
    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: dbPath,
      curriculumPackLoader: _loadA21Pack,
      starterDictionaryLoader: _loadStarterDict,
    );
    addTearDown(appDatabase.close);

    final db = await appDatabase.database;
    final cols = await _booksColumns(db);
    expect(
      cols,
      containsAll(<String>[
        'id',
        'book_key',
        'title',
        'level',
        'sort_order',
        'is_active',
      ]),
    );

    final preservedCards = await db.query(DatabaseSchema.leitnerCardsTable);
    expect(preservedCards, hasLength(1));
    expect(preservedCards.first['word'], 'Brücke');
    expect(preservedCards.first['box'], 3);

    final repo = CurriculumRepositoryImpl(appDatabase);
    final custom1 = await repo.createCustomBook(
      title: 'Übung B1.1',
      cefrLevel: 'B1.1',
    );
    final custom2 = await repo.createCustomBook(
      title: 'کتاب جدید',
      cefrLevel: 'B1.2',
    );
    final custom3 = await repo.createCustomBook(
      title: 'Übung B1.1',
      cefrLevel: 'B1.1',
    );

    expect(custom1.isSuccess, isTrue);
    expect(custom2.isSuccess, isTrue);
    expect(custom3.isSuccess, isTrue);
  });

  test('v3 to v4 self-healing migration adds missing books columns without wiping rows', () async {
    final tempDir = await Directory.systemTemp.createTemp('glasklar_v3_heal_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbPath = p.join(tempDir.path, 'broken_v3.db');

    final brokenV3 = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                level TEXT NOT NULL,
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
          await DatabaseSchema.ensureDictionaryEntriesSchema(db);
          await db.insert('books', <String, Object?>{
            'title': 'Legacy Custom',
            'level': 'A2.2',
            'is_active': 1,
          });
        },
      ),
    );
    await brokenV3.close();

    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: dbPath,
      curriculumPackLoader: () async => const <String>[],
      starterDictionaryLoader: () async => '',
    );
    addTearDown(appDatabase.close);

    final db = await appDatabase.database;
    final cols = await _booksColumns(db);
    expect(cols, containsAll(<String>['book_key', 'sort_order', 'is_active']));

    final repo = CurriculumRepositoryImpl(appDatabase);
    final booksBefore = (await repo.getBooks()).valueOrNull!;
    expect(booksBefore.any((b) => b.title == 'Legacy Custom'), isTrue);

    final created = await repo.createCustomBook(
      title: 'Menschen B1.1',
      cefrLevel: 'B1.1',
    );
    expect(created.isSuccess, isTrue);
  });

  test('createCustomBook surfaces actual SQLite DatabaseException message instead of hiding it', () async {
    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => const <String>[],
      starterDictionaryLoader: () async => '',
    );
    addTearDown(appDatabase.close);

    final db = await appDatabase.database;
    await db.execute('DROP TABLE ${DatabaseSchema.booksTable}');

    final repo = CurriculumRepositoryImpl(appDatabase);
    final result = await repo.createCustomBook(
      title: 'Should Fail',
      cefrLevel: 'B1.1',
    );

    expect(result.failureOrNull, isA<DatabaseFailure>());
    expect(result.failureOrNull!.message, contains('no such table: books'));
  });

  test('updateBook, delete pre-seeded book without re-seeding on reopen, and deleteLektion keeping Leitner cards', () async {
    final tempDir = await Directory.systemTemp.createTemp('glasklar_del_book_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbPath = p.join(tempDir.path, 'book_lifecycle.db');

    Future<List<String>> loadBothPacks() async => <String>[
      await File('assets/curriculum/menschen_a2_1.json').readAsString(),
      await File('assets/curriculum/menschen_a2_2.json').readAsString(),
    ];

    final db1 = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: dbPath,
      curriculumPackLoader: loadBothPacks,
      starterDictionaryLoader: () async => '',
    );

    final repo1 = CurriculumRepositoryImpl(db1);
    final initialBooks = (await repo1.getBooks()).valueOrNull!;
    expect(initialBooks, hasLength(2));
    final a21 = initialBooks.firstWhere((b) => b.bookKey == 'menschen_a2_1');
    final a22 = initialBooks.firstWhere((b) => b.bookKey == 'menschen_a2_2');
    expect(a21.isActive, isTrue);

    // Edit book title & CEFR level.
    final updateResult = await repo1.updateBook(
      bookId: a22.id,
      title: 'Menschen A2.2 (Edited)',
      cefrLevel: 'A2.2',
    );
    expect(updateResult.isSuccess, isTrue);

    // Seed a Leitner card referencing a Lektion in A2.2, then delete that Lektion.
    final a22Lektions = (await repo1.getLektionsForBook(a22.id)).valueOrNull!;
    final targetLektion = a22Lektions.first;
    final rawDb = await db1.database;
    await rawDb.insert(DatabaseSchema.leitnerCardsTable, <String, Object?>{
      'word': 'Gitarre',
      'article': 'die',
      'persian_meaning': 'گیتار',
      'lektion_id': targetLektion.id,
      'box': 2,
      'next_review_date': '2027-01-01',
      'created_at': '2026-12-28T00:00:00Z',
    });

    final delLektionResult = await repo1.deleteLektion(targetLektion.id);
    expect(delLektionResult.isSuccess, isTrue);

    final preservedCards = await rawDb.query(
      DatabaseSchema.leitnerCardsTable,
      where: 'word = ?',
      whereArgs: <Object?>['Gitarre'],
    );
    expect(preservedCards, hasLength(1));
    expect(preservedCards.first['lektion_id'], isNull);

    // Delete pre-seeded active book Menschen A2.1 -> should activate A2.2.
    final deleteResult = await repo1.deleteBook(a21.id);
    expect(deleteResult.isSuccess, isTrue);
    expect(deleteResult.valueOrNull, a22.id);

    final afterDeleteBooks = (await repo1.getBooks()).valueOrNull!;
    expect(afterDeleteBooks, hasLength(1));
    expect(afterDeleteBooks.first.id, a22.id);
    expect(afterDeleteBooks.first.title, 'Menschen A2.2 (Edited)');
    expect(afterDeleteBooks.first.isActive, isTrue);

    await db1.close();

    // Reopen database: seeder MUST NOT re-insert deleted Menschen A2.1.
    final db2 = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: dbPath,
      curriculumPackLoader: loadBothPacks,
      starterDictionaryLoader: () async => '',
    );
    addTearDown(db2.close);

    final repo2 = CurriculumRepositoryImpl(db2);
    final reopenedBooks = (await repo2.getBooks()).valueOrNull!;
    expect(reopenedBooks, hasLength(1));
    expect(reopenedBooks.first.bookKey, 'menschen_a2_2');
    expect(reopenedBooks.first.isActive, isTrue);
  });
}
