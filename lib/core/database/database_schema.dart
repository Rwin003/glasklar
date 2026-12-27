/// Normalized SQLite table names, column constants, and DDL statements.
abstract final class DatabaseSchema {
  // Table names
  static const String booksTable = 'books';
  static const String lektionsTable = 'lektions';
  static const String bookVocabTable = 'book_vocab';
  static const String leitnerCardsTable = 'leitner_cards';
  static const String dictionaryFtsTable = 'dictionary_fts';
  static const String studySessionsTable = 'study_sessions';
  static const String weeklyExamsTable = 'weekly_exams';
  static const String weaknessesTable = 'weaknesses';

  /// DDL for all normalized tables and indexes created in schema version 2.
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
    '''
    CREATE VIRTUAL TABLE $dictionaryFtsTable USING fts5(
      word,
      article,
      plural,
      verb_forms,
      persian_meaning,
      example_de,
      example_fa,
      source
    )
    ''',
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
}
