import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/core/database/database_seeder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppDatabase appDatabase;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('creates all 7 required tables including FTS5 dictionary', () async {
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
        DatabaseSchema.leitnerCardsTable,
        DatabaseSchema.dictionaryFtsTable,
        DatabaseSchema.studySessionsTable,
        DatabaseSchema.weeklyExamsTable,
        DatabaseSchema.weaknessesTable,
      ]),
    );
  });

  test('seeds Menschen A2.1 with 12 Lektions idempotently', () async {
    final db = await appDatabase.database;

    // Invoke seeder a second time to verify idempotency.
    await DatabaseSeeder.seedInitialCurriculum(db);

    final books = await db.query(DatabaseSchema.booksTable);
    expect(books, hasLength(1));
    expect(books.first['title'], 'Menschen A2.1');
    expect(books.first['level'], 'A2.1');
    expect(books.first['is_active'], 1);

    final lektions = await db.query(
      DatabaseSchema.lektionsTable,
      orderBy: 'number ASC',
    );
    expect(lektions, hasLength(12));
    expect(lektions.first['number'], 1);
    expect(lektions.last['number'], 12);
    expect(lektions.first['title'], 'Was für ein Mensch ist er?');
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
