import 'dart:developer' as developer;

import 'package:sqflite/sqflite.dart';

/// Normalized SQLite table names, column constants, and DDL statements.
abstract final class DatabaseSchema {
  // Table names
  static const String booksTable = 'books';
  static const String lektionsTable = 'lektions';
  static const String bookVocabTable = 'book_vocab';
  static const String leitnerCardsTable = 'leitner_cards';
  static const String dictionaryEntriesTable = 'dictionary_entries';
  static const String dictionaryFtsTable = 'dictionary_fts';
  static const String studySessionsTable = 'study_sessions';
  static const String weeklyExamsTable = 'weekly_exams';
  static const String weaknessesTable = 'weaknesses';
  static const String dismissedBundledBooksTable = 'dismissed_bundled_books';

  /// SQLite expression matching `GermanTextNormalizer.normalize` for umlauts & `ß`.
  static String sqlNormalizeWordExpr(String column) {
    return 'LOWER(TRIM('
        'REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE('
        "COALESCE($column, ''), "
        "'ß', 'ss'), "
        "'Ä', 'a'), 'ä', 'a'), "
        "'Ö', 'o'), 'ö', 'o'), "
        "'Ü', 'u'), 'ü', 'u')"
        '))';
  }

  /// Core DDL for all tables and standard indexes (v6) — zero FTS5 dependency.
  static const List<String> coreCreateStatements = <String>[
    '''
    CREATE TABLE $booksTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      book_key TEXT UNIQUE,
      title TEXT NOT NULL,
      level TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 0
    )
    ''',
    '''
    CREATE TABLE $lektionsTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      book_id INTEGER NOT NULL,
      number INTEGER NOT NULL,
      title TEXT NOT NULL,
      grammar_topics_json TEXT NOT NULL,
      roleplay_scenario TEXT NOT NULL,
      is_completed INTEGER NOT NULL DEFAULT 0,
      UNIQUE(book_id, number),
      FOREIGN KEY(book_id) REFERENCES $booksTable(id) ON DELETE CASCADE
    )
    ''',
    '''
    CREATE TABLE $bookVocabTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      lektion_id INTEGER NOT NULL,
      word TEXT NOT NULL,
      article TEXT,
      plural TEXT,
      verb_forms TEXT,
      persian_meaning TEXT NOT NULL,
      example_de TEXT,
      example_fa TEXT,
      FOREIGN KEY(lektion_id) REFERENCES $lektionsTable(id) ON DELETE CASCADE
    )
    ''',
    '''
    CREATE UNIQUE INDEX idx_book_vocab_lektion_word
    ON $bookVocabTable (lektion_id, LOWER(word), COALESCE(article, ''))
    ''',
    '''
    CREATE TABLE $leitnerCardsTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      word TEXT NOT NULL,
      article TEXT,
      plural TEXT,
      verb_forms TEXT,
      persian_meaning TEXT NOT NULL,
      example_de TEXT,
      example_fa TEXT,
      lektion_id INTEGER,
      box INTEGER NOT NULL DEFAULT 1 CHECK(box BETWEEN 1 AND 5),
      next_review_date TEXT NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY(lektion_id) REFERENCES $lektionsTable(id) ON DELETE SET NULL
    )
    ''',
    '''
    CREATE INDEX idx_leitner_due_box
    ON $leitnerCardsTable (next_review_date, box)
    ''',
    '''
    CREATE UNIQUE INDEX idx_leitner_word_article
    ON $leitnerCardsTable (LOWER(word), COALESCE(article, ''))
    ''',
    ..._dictionaryEntriesDdlStatements,
    '''
    CREATE TABLE $studySessionsTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      started_at TEXT NOT NULL,
      duration_seconds INTEGER NOT NULL CHECK(duration_seconds >= 0),
      category TEXT NOT NULL
    )
    ''',
    '''
    CREATE INDEX idx_study_sessions_date
    ON $studySessionsTable (date)
    ''',
    '''
    CREATE TABLE $weeklyExamsTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      up_to_lektion INTEGER NOT NULL,
      lesen_score INTEGER NOT NULL,
      hoeren_score INTEGER NOT NULL,
      schreiben_score INTEGER NOT NULL,
      sprechen_score INTEGER NOT NULL,
      details_json TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE $weaknessesTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tag TEXT NOT NULL UNIQUE,
      description_fa TEXT NOT NULL,
      occurrence_count INTEGER NOT NULL DEFAULT 1,
      last_seen TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS $dismissedBundledBooksTable (
      book_key TEXT PRIMARY KEY,
      dismissed_at TEXT NOT NULL
    )
    ''',
  ];

  /// Optional FTS5 virtual table and sync triggers (skipped on devices lacking FTS5).
  static const List<String> fts5CreateStatements = <String>[
    '''
    CREATE VIRTUAL TABLE IF NOT EXISTS $dictionaryFtsTable USING fts5(
      word,
      article,
      plural,
      verb_forms,
      persian_meaning,
      example_de,
      example_fa,
      source,
      content='$dictionaryEntriesTable',
      content_rowid='id',
      tokenize='unicode61 remove_diacritics 2'
    )
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS dictionary_entries_ai
    AFTER INSERT ON $dictionaryEntriesTable BEGIN
      INSERT INTO $dictionaryFtsTable(
        rowid, word, article, plural, verb_forms,
        persian_meaning, example_de, example_fa, source
      ) VALUES (
        new.id, new.word, new.article, new.plural, new.verb_forms,
        new.persian_meaning, new.example_de, new.example_fa, new.source
      );
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS dictionary_entries_ad
    AFTER DELETE ON $dictionaryEntriesTable BEGIN
      INSERT INTO $dictionaryFtsTable(
        $dictionaryFtsTable, rowid, word, article, plural, verb_forms,
        persian_meaning, example_de, example_fa, source
      ) VALUES (
        'delete', old.id, old.word, old.article, old.plural, old.verb_forms,
        old.persian_meaning, old.example_de, old.example_fa, old.source
      );
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS dictionary_entries_au
    AFTER UPDATE ON $dictionaryEntriesTable BEGIN
      INSERT INTO $dictionaryFtsTable(
        $dictionaryFtsTable, rowid, word, article, plural, verb_forms,
        persian_meaning, example_de, example_fa, source
      ) VALUES (
        'delete', old.id, old.word, old.article, old.plural, old.verb_forms,
        old.persian_meaning, old.example_de, old.example_fa, old.source
      );
      INSERT INTO $dictionaryFtsTable(
        rowid, word, article, plural, verb_forms,
        persian_meaning, example_de, example_fa, source
      ) VALUES (
        new.id, new.word, new.article, new.plural, new.verb_forms,
        new.persian_meaning, new.example_de, new.example_fa, new.source
      );
    END
    ''',
  ];

  /// Legacy combined DDL list (kept for reference / backwards compatibility).
  static const List<String> createStatements = <String>[
    ...coreCreateStatements,
    ...fts5CreateStatements,
  ];

  static const List<String> _dictionaryEntriesDdlStatements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS $dictionaryEntriesTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      word TEXT NOT NULL,
      word_normalized TEXT NOT NULL DEFAULT '',
      article TEXT,
      plural TEXT,
      verb_forms TEXT,
      persian_meaning TEXT NOT NULL,
      example_de TEXT,
      example_fa TEXT,
      source TEXT NOT NULL DEFAULT 'starter',
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_dict_word_article
    ON $dictionaryEntriesTable (LOWER(word), COALESCE(article, ''))
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_dict_source
    ON $dictionaryEntriesTable (source)
    ''',
    '''
    CREATE INDEX IF NOT EXISTS idx_dictionary_word_normalized
    ON $dictionaryEntriesTable (word_normalized)
    ''',
  ];

  /// Idempotently ensures the `books` table, its unique `book_key` index, and
  /// `book_vocab` match the v5 schema without wiping existing user rows.
  static Future<void> ensureBooksTableSchema(DatabaseExecutor db) async {
    final columnRows = await db.rawQuery('PRAGMA table_info($booksTable)');
    final columns = columnRows
        .map((row) => (row['name'] as String? ?? '').toLowerCase())
        .toSet();

    if (!columns.contains('book_key')) {
      await db.execute('ALTER TABLE $booksTable ADD COLUMN book_key TEXT');
    }
    if (!columns.contains('sort_order')) {
      await db.execute(
        'ALTER TABLE $booksTable ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (!columns.contains('is_active')) {
      await db.execute(
        'ALTER TABLE $booksTable ADD COLUMN is_active INTEGER NOT NULL DEFAULT 0',
      );
    }

    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_books_book_key ON $booksTable (book_key)',
    );

    await db.execute('''
      UPDATE $booksTable
      SET book_key = 'menschen_a2_1',
          sort_order = CASE WHEN sort_order = 0 THEN 1 ELSE sort_order END
      WHERE (book_key IS NULL OR TRIM(book_key) = '')
        AND title = 'Menschen A2.1'
        AND NOT EXISTS (
          SELECT 1 FROM $booksTable WHERE book_key = 'menschen_a2_1'
        )
    ''');
    await db.execute('''
      UPDATE $booksTable
      SET book_key = 'menschen_a2_2',
          sort_order = CASE WHEN sort_order = 0 THEN 2 ELSE sort_order END
      WHERE (book_key IS NULL OR TRIM(book_key) = '')
        AND title = 'Menschen A2.2'
        AND NOT EXISTS (
          SELECT 1 FROM $booksTable WHERE book_key = 'menschen_a2_2'
        )
    ''');
    await db.execute('''
      UPDATE $booksTable
      SET book_key = 'book_' || id
      WHERE book_key IS NULL OR TRIM(book_key) = ''
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $bookVocabTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lektion_id INTEGER NOT NULL,
        word TEXT NOT NULL,
        article TEXT,
        plural TEXT,
        verb_forms TEXT,
        persian_meaning TEXT NOT NULL,
        example_de TEXT,
        example_fa TEXT,
        FOREIGN KEY(lektion_id) REFERENCES $lektionsTable(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_book_vocab_lektion_word
      ON $bookVocabTable (lektion_id, LOWER(word), COALESCE(article, ''))
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $dismissedBundledBooksTable (
        book_key TEXT PRIMARY KEY,
        dismissed_at TEXT NOT NULL
      )
    ''');
  }

  /// Idempotently ensures `dictionary_entries` has `word_normalized`, its index,
  /// and backfilled normalized values for all existing rows.
  static Future<void> ensureDictionaryEntriesSchema(DatabaseExecutor db) async {
    await db.execute(_dictionaryEntriesDdlStatements.first);

    final columnRows = await db.rawQuery(
      'PRAGMA table_info($dictionaryEntriesTable)',
    );
    final columns = columnRows
        .map((row) => (row['name'] as String? ?? '').toLowerCase())
        .toSet();

    if (!columns.contains('word_normalized')) {
      await db.execute(
        "ALTER TABLE $dictionaryEntriesTable ADD COLUMN word_normalized TEXT NOT NULL DEFAULT ''",
      );
    }

    for (final indexStmt in _dictionaryEntriesDdlStatements.skip(1)) {
      await db.execute(indexStmt);
    }

    await db.execute('''
      UPDATE $dictionaryEntriesTable
      SET word_normalized = ${sqlNormalizeWordExpr('word')}
      WHERE word_normalized = ''
    ''');
  }

  /// Attempts to create the optional FTS5 virtual table and sync triggers.
  ///
  /// Returns `false` (and drops any partial triggers) when the device's system
  /// SQLite build lacks the `fts5` module (e.g., some Android OEM ROMs).
  static Future<bool> trySetupFts5(
    DatabaseExecutor db, {
    bool rebuild = false,
  }) async {
    try {
      for (final statement in fts5CreateStatements) {
        await db.execute(statement);
      }
      if (rebuild) {
        await db.execute(
          "INSERT INTO $dictionaryFtsTable($dictionaryFtsTable) VALUES('rebuild')",
        );
      }
      return true;
    } catch (e) {
      developer.log(
        'SQLite FTS5 unavailable; falling back to indexed word_normalized search ($e).',
        name: 'Glasklar.Database',
      );
      await dropFts5Artifacts(db);
      return false;
    }
  }

  /// Drops FTS5 triggers and virtual table safely so inserts never fail.
  static Future<void> dropFts5Artifacts(DatabaseExecutor db) async {
    for (final stmt in const <String>[
      'DROP TRIGGER IF EXISTS dictionary_entries_ai',
      'DROP TRIGGER IF EXISTS dictionary_entries_ad',
      'DROP TRIGGER IF EXISTS dictionary_entries_au',
      'DROP TABLE IF EXISTS $dictionaryFtsTable',
    ]) {
      try {
        await db.execute(stmt);
      } catch (_) {
        // Ignore cleanup failures if module/table was never created.
      }
    }
  }

  /// Incremental migration statements from schema version 1 to version 2.
  static const List<String> migrateV1ToV2Statements = <String>[
    'ALTER TABLE $booksTable ADD COLUMN book_key TEXT',
    'ALTER TABLE $booksTable ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0',
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_books_book_key ON $booksTable (book_key)',
    '''
    UPDATE $booksTable
    SET book_key = 'menschen_a2_1', sort_order = 1
    WHERE book_key IS NULL AND title = 'Menschen A2.1'
    ''',
    '''
    CREATE TABLE IF NOT EXISTS $bookVocabTable (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      lektion_id INTEGER NOT NULL,
      word TEXT NOT NULL,
      article TEXT,
      plural TEXT,
      verb_forms TEXT,
      persian_meaning TEXT NOT NULL,
      example_de TEXT,
      example_fa TEXT,
      FOREIGN KEY(lektion_id) REFERENCES $lektionsTable(id) ON DELETE CASCADE
    )
    ''',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_book_vocab_lektion_word
    ON $bookVocabTable (lektion_id, LOWER(word), COALESCE(article, ''))
    ''',
  ];

  /// Safely copies legacy v1/v2 `dictionary_fts` rows if present before v3 rebuild.
  static Future<void> copyLegacyFtsToEntriesIfPresent(
    DatabaseExecutor db,
  ) async {
    try {
      final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type IN ('table', 'virtual table') AND name = ?",
        <Object?>[dictionaryFtsTable],
      );
      if (rows.isEmpty) {
        return;
      }
      await db.execute('''
        INSERT OR IGNORE INTO $dictionaryEntriesTable (
          word, word_normalized, article, plural, verb_forms, persian_meaning,
          example_de, example_fa, source, updated_at
        )
        SELECT
          TRIM(word),
          ${sqlNormalizeWordExpr('word')},
          NULLIF(TRIM(COALESCE(article, '')), ''),
          NULLIF(TRIM(COALESCE(plural, '')), ''),
          NULLIF(TRIM(COALESCE(verb_forms, '')), ''),
          TRIM(persian_meaning),
          NULLIF(TRIM(COALESCE(example_de, '')), ''),
          NULLIF(TRIM(COALESCE(example_fa, '')), ''),
          COALESCE(NULLIF(TRIM(COALESCE(source, '')), ''), 'starter'),
          CURRENT_TIMESTAMP
        FROM $dictionaryFtsTable
        WHERE TRIM(COALESCE(word, '')) != '' AND TRIM(COALESCE(persian_meaning, '')) != ''
      ''');
    } catch (e) {
      developer.log(
        'Skipped legacy dictionary_fts copy during migration ($e).',
        name: 'Glasklar.Database',
      );
    }
  }
}
