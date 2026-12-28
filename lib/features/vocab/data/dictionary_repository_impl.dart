import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/network/gemini_client.dart';
import '../../../core/network/gemini_models.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/secure_storage_service.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/german_article_helper.dart';
import '../../../core/utils/german_text_normalizer.dart';
import '../domain/entities/dictionary_entry.dart';
import '../domain/repositories/dictionary_repository.dart';

/// Hybrid offline-first dictionary backed by SQLite FTS5 + Gemini AI cache.
class DictionaryRepositoryImpl implements DictionaryRepository {
  DictionaryRepositoryImpl({
    required this._appDatabase,
    required this._geminiClient,
    required this._secureStorage,
    required this._preferences,
    DatabaseFactory? externalDbFactory,
  }) : _externalDbFactory = externalDbFactory ?? sqfliteDatabaseFactoryDefault;

  final AppDatabase _appDatabase;
  final GeminiClient _geminiClient;
  final SecureStorageService _secureStorage;
  final PreferencesService _preferences;
  final DatabaseFactory _externalDbFactory;

  static const Map<String, Object?> _lookupResponseSchema = <String, Object?>{
    'type': 'OBJECT',
    'properties': <String, Object?>{
      'word': <String, Object?>{'type': 'STRING'},
      'article': <String, Object?>{'type': 'STRING', 'nullable': true},
      'plural': <String, Object?>{'type': 'STRING', 'nullable': true},
      'verb_forms': <String, Object?>{'type': 'STRING', 'nullable': true},
      'persian_meaning': <String, Object?>{'type': 'STRING'},
      'example_de': <String, Object?>{'type': 'STRING', 'nullable': true},
      'example_fa': <String, Object?>{'type': 'STRING', 'nullable': true},
    },
    'required': <String>['word', 'persian_meaning'],
  };

  /// Sanitizes user input into a safe FTS5 prefix `MATCH` expression.
  ///
  /// Strips punctuation that could trigger FTS5 syntax errors (`-`, `"`, `*`,
  /// `:`, `(`, `)`, `^`, `'`) and appends `*` for instant prefix matching across
  /// German words, umlauts, and Persian Unicode tokens.
  static String buildFts5MatchQuery(String raw) {
    final sanitized = raw
        .replaceAll(RegExp(r'["*^:()\-+.,!?;/\\\[\]{}]'), ' ')
        .trim();
    if (sanitized.isEmpty) {
      return '';
    }
    final tokens = sanitized
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .map((token) => '$token*')
        .toList();
    return tokens.join(' ');
  }

  @override
  Future<Result<List<DictionaryEntry>>> searchOffline(
    String query, {
    int limit = 40,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const Success<List<DictionaryEntry>>(<DictionaryEntry>[]);
    }

    try {
      final db = await _appDatabase.database;
      final matchQuery = buildFts5MatchQuery(trimmed);

      if (_appDatabase.isFts5Available && matchQuery.isNotEmpty) {
        try {
          final rows = await db.rawQuery(
            '''
            SELECT e.*
            FROM ${DatabaseSchema.dictionaryFtsTable} f
            INNER JOIN ${DatabaseSchema.dictionaryEntriesTable} e
              ON e.id = f.rowid
            WHERE ${DatabaseSchema.dictionaryFtsTable} MATCH ?
            ORDER BY bm25(${DatabaseSchema.dictionaryFtsTable}) ASC,
                     LENGTH(e.word) ASC
            LIMIT ?
            ''',
            <Object?>[matchQuery, limit],
          );
          return Success<List<DictionaryEntry>>(rows.map(_fromRow).toList());
        } catch (_) {
          // Transparently fall back to indexed word_normalized search.
        }
      }

      final fallbackRows = await _searchNormalizedFallback(
        db,
        trimmed,
        limit: limit,
      );
      return Success<List<DictionaryEntry>>(
        fallbackRows.map(_fromRow).toList(),
      );
    } catch (e) {
      return Err<List<DictionaryEntry>>(
        DatabaseFailure(message: 'Offline dictionary search failed.', cause: e),
      );
    }
  }

  Future<List<Map<String, Object?>>> _searchNormalizedFallback(
    Database db,
    String rawQuery, {
    required int limit,
  }) async {
    final normalized = GermanTextNormalizer.normalize(rawQuery);
    final escapedNorm = GermanTextNormalizer.escapeLikePattern(normalized);
    final escapedRaw = GermanTextNormalizer.escapeLikePattern(rawQuery);
    final prefixNorm = '$escapedNorm%';
    final containsNorm = '%$escapedNorm%';
    final containsRaw = '%$escapedRaw%';

    return db.rawQuery(
      '''
      SELECT *
      FROM ${DatabaseSchema.dictionaryEntriesTable}
      WHERE word_normalized LIKE ? ESCAPE '\\'
         OR word_normalized LIKE ? ESCAPE '\\'
         OR word LIKE ? ESCAPE '\\'
         OR persian_meaning LIKE ? ESCAPE '\\'
      ORDER BY
        CASE
          WHEN word_normalized = ? THEN 0
          WHEN word_normalized LIKE ? ESCAPE '\\' THEN 1
          WHEN word_normalized LIKE ? ESCAPE '\\' THEN 2
          ELSE 3
        END ASC,
        LENGTH(word) ASC
      LIMIT ?
      ''',
      <Object?>[
        prefixNorm,
        containsNorm,
        containsRaw,
        containsRaw,
        normalized,
        prefixNorm,
        containsNorm,
        limit,
      ],
    );
  }

  @override
  Future<Result<DictionaryEntry>> lookupWithAiAndCache(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const Err<DictionaryEntry>(
        ValidationFailure(
          message: 'Enter a German or Persian word to look up.',
        ),
      );
    }

    final apiKey = await _secureStorage.readGeminiApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const Err<DictionaryEntry>(ApiKeyMissingFailure());
    }

    final model = _preferences.geminiModel;
    final response = await _geminiClient.generateStructuredJson(
      apiKey: apiKey,
      model: model,
      systemInstruction:
          'You are a precise German-Persian dictionary for CEFR A1-B1 learners. '
          'Return a single accurate JSON object. For German nouns, set "article" '
          'to strictly "der", "die", or "das" and provide "plural". For verbs, '
          'set "article" to null and provide "verb_forms" as '
          '"Präsens · Präteritum · Perfekt". Give a natural Persian meaning and '
          'one clear A2 German example sentence with its Persian translation.',
      parts: <GeminiPart>[
        GeminiTextPart(
          'Look up the following German or Persian entry: "$trimmed"',
        ),
      ],
      responseSchema: _lookupResponseSchema,
      temperature: 0.2,
    );

    final json = response.valueOrNull;
    if (json == null) {
      return Err<DictionaryEntry>(response.failureOrNull!);
    }

    final parsed = _parseAiEntry(json);
    final entry = parsed.valueOrNull;
    if (entry == null) {
      return Err<DictionaryEntry>(parsed.failureOrNull!);
    }

    final savedIdResult = await upsertEntry(entry);
    final savedId = savedIdResult.valueOrNull;
    if (savedId == null) {
      return Err<DictionaryEntry>(savedIdResult.failureOrNull!);
    }

    return Success<DictionaryEntry>(
      DictionaryEntry(
        id: savedId,
        word: entry.word,
        article: entry.article,
        plural: entry.plural,
        verbForms: entry.verbForms,
        persianMeaning: entry.persianMeaning,
        exampleDe: entry.exampleDe,
        exampleFa: entry.exampleFa,
        source: DictionarySource.aiCache,
        updatedAt: entry.updatedAt,
      ),
    );
  }

  Result<DictionaryEntry> _parseAiEntry(Map<String, dynamic> json) {
    final word = _cleanNullable(json['word']);
    final meaning = _cleanNullable(json['persian_meaning']);
    if (word == null || meaning == null) {
      return const Err<DictionaryEntry>(
        ParseFailure(
          message: 'Gemini response missed required word or Persian meaning.',
        ),
      );
    }

    final rawArticle = _cleanNullable(json['article']);
    final normalizedArticle = rawArticle == null
        ? null
        : GermanArticle.tryParse(rawArticle)?.label;

    return Success<DictionaryEntry>(
      DictionaryEntry(
        word: word,
        article: normalizedArticle,
        plural: _cleanNullable(json['plural']),
        verbForms: _cleanNullable(json['verb_forms']),
        persianMeaning: meaning,
        exampleDe: _cleanNullable(json['example_de']),
        exampleFa: _cleanNullable(json['example_fa']),
        source: DictionarySource.aiCache,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Future<Result<int>> upsertEntry(DictionaryEntry entry) async {
    try {
      final db = await _appDatabase.database;
      final normalizedArticle = entry.article?.trim().toLowerCase();
      final articleValue =
          (normalizedArticle == null || normalizedArticle.isEmpty)
          ? null
          : normalizedArticle;

      final existing = await db.query(
        DatabaseSchema.dictionaryEntriesTable,
        columns: const <String>['id'],
        where: "LOWER(word) = LOWER(?) AND COALESCE(article, '') = ?",
        whereArgs: <Object?>[entry.word.trim(), articleValue ?? ''],
        limit: 1,
      );

      final cleanedWord = entry.word.trim();
      final payload = <String, Object?>{
        'word': cleanedWord,
        'word_normalized': GermanTextNormalizer.normalize(cleanedWord),
        'article': articleValue,
        'plural': _cleanNullable(entry.plural),
        'verb_forms': _cleanNullable(entry.verbForms),
        'persian_meaning': entry.persianMeaning.trim(),
        'example_de': _cleanNullable(entry.exampleDe),
        'example_fa': _cleanNullable(entry.exampleFa),
        'source': entry.source.storageKey,
        'updated_at': entry.updatedAt.toUtc().toIso8601String(),
      };

      if (existing.isNotEmpty) {
        final id = existing.first['id'] as int;
        await db.update(
          DatabaseSchema.dictionaryEntriesTable,
          payload,
          where: 'id = ?',
          whereArgs: <Object?>[id],
        );
        return Success<int>(id);
      }

      final id = await db.insert(
        DatabaseSchema.dictionaryEntriesTable,
        payload,
      );
      return Success<int>(id);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: 'Failed to cache dictionary entry locally.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int>> getEntryCount() async {
    try {
      final db = await _appDatabase.database;
      final count =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${DatabaseSchema.dictionaryEntriesTable}',
            ),
          ) ??
          0;
      return Success<int>(count);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: 'Failed to count offline dictionary entries.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int>> addEntryToLeitner(
    DictionaryEntry entry, {
    required DateTime today,
  }) async {
    try {
      final db = await _appDatabase.database;
      final id = await db.insert(
        DatabaseSchema.leitnerCardsTable,
        <String, Object?>{
          'word': entry.word.trim(),
          'article': _cleanNullable(entry.article),
          'plural': _cleanNullable(entry.plural),
          'verb_forms': _cleanNullable(entry.verbForms),
          'persian_meaning': entry.persianMeaning.trim(),
          'example_de': _cleanNullable(entry.exampleDe),
          'example_fa': _cleanNullable(entry.exampleFa),
          'lektion_id': null,
          'box': 1,
          'next_review_date': AppDateUtils.formatIsoDate(today),
          'created_at': today.toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (id == 0) {
        return const Err<int>(
          ValidationFailure(
            message: 'This word is already in your Leitner deck.',
          ),
        );
      }
      return Success<int>(id);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: 'Failed to add word to Leitner Box 1.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<DictionaryImportResult>> importExternalSqliteDb(
    String filePath,
  ) async {
    Database? externalDb;
    try {
      externalDb = await _externalDbFactory.openDatabase(
        filePath,
        options: OpenDatabaseOptions(readOnly: true),
      );

      final tableRows = await externalDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type IN ('table', 'virtual table')",
      );
      final availableTables = tableRows
          .map((row) => row['name'] as String?)
          .whereType<String>()
          .toSet();

      const candidateTables = <String>[
        'dictionary_entries',
        'dictionary_fts',
        'dictionary',
        'words',
        'entries',
      ];
      String? targetTable;
      for (final candidate in candidateTables) {
        if (availableTables.contains(candidate)) {
          targetTable = candidate;
          break;
        }
      }
      if (targetTable == null) {
        return const Err<DictionaryImportResult>(
          ValidationFailure(
            message: 'Unrecognized SQLite dictionary schema. Expected a dictionary_entries, dictionary_fts, dictionary, words, or entries table.',
          ),
        );
      }

      final colInfo = await externalDb.rawQuery(
        'PRAGMA table_info("$targetTable")',
      );
      final columns = colInfo
          .map((row) => (row['name'] as String?)?.toLowerCase())
          .whereType<String>()
          .toSet();

      if (!columns.contains('word')) {
        return Err<DictionaryImportResult>(
          ValidationFailure(
            message:
                'Dictionary table "$targetTable" is missing a "word" column.',
          ),
        );
      }

      String? meaningColumn;
      for (final candidate in const <String>[
        'persian_meaning',
        'meaning',
        'translation',
      ]) {
        if (columns.contains(candidate)) {
          meaningColumn = candidate;
          break;
        }
      }
      if (meaningColumn == null) {
        return Err<DictionaryImportResult>(
          ValidationFailure(
            message:
                'Dictionary table "$targetTable" must include persian_meaning, meaning, or translation.',
          ),
        );
      }

      final targetDb = await _appDatabase.database;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      var added = 0;
      var skipped = 0;
      var offset = 0;
      const batchSize = 500;

      while (true) {
        final rows = await externalDb.rawQuery(
          'SELECT * FROM "$targetTable" LIMIT ? OFFSET ?',
          <Object?>[batchSize, offset],
        );
        if (rows.isEmpty) {
          break;
        }

        await targetDb.transaction((txn) async {
          for (final row in rows) {
            final word = _cleanNullable(row['word']);
            final meaning = _cleanNullable(row[meaningColumn]);
            if (word == null || meaning == null) {
              skipped++;
              continue;
            }
            final rawArticle = columns.contains('article')
                ? _cleanNullable(row['article'])
                : null;
            final article = rawArticle == null
                ? null
                : GermanArticle.tryParse(rawArticle)?.label;

            final insertedId = await txn.insert(
              DatabaseSchema.dictionaryEntriesTable,
              <String, Object?>{
                'word': word,
                'word_normalized': GermanTextNormalizer.normalize(word),
                'article': article,
                'plural': columns.contains('plural')
                    ? _cleanNullable(row['plural'])
                    : null,
                'verb_forms': columns.contains('verb_forms')
                    ? _cleanNullable(row['verb_forms'])
                    : null,
                'persian_meaning': meaning,
                'example_de': columns.contains('example_de')
                    ? _cleanNullable(row['example_de'])
                    : null,
                'example_fa': columns.contains('example_fa')
                    ? _cleanNullable(row['example_fa'])
                    : null,
                'source': DictionarySource.imported.storageKey,
                'updated_at': nowIso,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (insertedId > 0) {
              added++;
            } else {
              skipped++;
            }
          }
        });

        offset += rows.length;
        if (rows.length < batchSize) {
          break;
        }
      }

      return Success<DictionaryImportResult>(
        DictionaryImportResult(addedCount: added, skippedCount: skipped),
      );
    } catch (e) {
      return Err<DictionaryImportResult>(
        DatabaseFailure(
          message: 'Failed to import external SQLite dictionary.',
          cause: e,
        ),
      );
    } finally {
      if (externalDb != null && externalDb.isOpen) {
        await externalDb.close();
      }
    }
  }

  DictionaryEntry _fromRow(Map<String, Object?> row) {
    return DictionaryEntry(
      id: row['id'] as int?,
      word: row['word'] as String? ?? '',
      article: row['article'] as String?,
      plural: row['plural'] as String?,
      verbForms: row['verb_forms'] as String?,
      persianMeaning: row['persian_meaning'] as String? ?? '',
      exampleDe: row['example_de'] as String?,
      exampleFa: row['example_fa'] as String?,
      source: DictionarySource.fromStorageKey(row['source'] as String?),
      updatedAt:
          DateTime.tryParse(row['updated_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  static String? _cleanNullable(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
