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

  /// DDL for all normalized tables, FTS5 virtual table, and triggers (v4).
  static const List<String> createStatements = <String>[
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
    ..._dictionaryV3DdlStatements,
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
  ];

  static const List<String> _dictionaryV3DdlStatements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS $dictionaryEntriesTable (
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

  /// Idempotently ensures the `books` table, its unique `book_key` index, and
  /// `book_vocab` match the v4 schema without wiping existing user rows.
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

    // Backfill legacy/blank book keys safely so lookups remain consistent.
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

  /// Incremental migration statements from schema version 2 to version 3.
  ///
  /// Moves dictionary storage to normalized [dictionaryEntriesTable] backed by
  /// an external-content FTS5 virtual table kept in sync via SQLite triggers.
  static const List<String> migrateV2ToV3Statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS $dictionaryEntriesTable (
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
    INSERT OR IGNORE INTO $dictionaryEntriesTable (
      word, article, plural, verb_forms, persian_meaning,
      example_de, example_fa, source, updated_at
    )
    SELECT
      TRIM(word),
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
    ''',
    'DROP TABLE IF EXISTS $dictionaryFtsTable',
    ..._dictionaryV3DdlStatements,
    "INSERT INTO $dictionaryFtsTable($dictionaryFtsTable) VALUES('rebuild')",
  ];
}
