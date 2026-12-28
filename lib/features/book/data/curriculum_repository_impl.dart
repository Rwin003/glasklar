import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/german_text_normalizer.dart';
import '../domain/entities/book_entities.dart';
import '../domain/entities/curriculum_book_pack.dart';
import '../domain/entities/pdf_lektion_import.dart';
import '../domain/repositories/curriculum_repository.dart';
import 'curriculum_seeder.dart';

/// SQLite-backed implementation of [CurriculumRepository].
class CurriculumRepositoryImpl implements CurriculumRepository {
  const CurriculumRepositoryImpl(this._appDatabase);

  final AppDatabase _appDatabase;

  static int _customBookCounter = 0;
  static final Random _random = Random();

  /// Returns a diacritic-folded, article-stripped comparison key for German words
  /// so `"das Haus"` and `"Haus"` or `"Straße"` and `"strasse"` match cleanly.
  static String normalizeGermanWordKey(String rawWord) {
    var cleaned = rawWord.trim();
    final prefixMatch = RegExp(
      r'^(der|die|das)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (prefixMatch != null) {
      final stripped = prefixMatch.group(2)?.trim();
      if (stripped != null && stripped.isNotEmpty) {
        cleaned = stripped;
      }
    }
    return GermanTextNormalizer.normalize(cleaned);
  }

  static (String word, String? article) _splitLeadingArticle(
    String rawWord,
    String? existingArticle,
  ) {
    var word = rawWord.trim();
    var article = _cleanNullable(existingArticle);
    final prefixMatch = RegExp(
      r'^(der|die|das)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(word);
    if (prefixMatch != null) {
      article ??= prefixMatch.group(1)?.toLowerCase();
      final stripped = prefixMatch.group(2)?.trim();
      if (stripped != null && stripped.isNotEmpty) {
        word = stripped;
      }
    }
    return (word, article);
  }

  /// Generates a guaranteed-unique, ASCII-safe `book_key` for any textbook title
  /// (including spaces, German umlauts, Persian/Unicode text, and duplicates).
  static String generateUniqueBookKey(String title) {
    final transliterated = title
        .trim()
        .toLowerCase()
        .replaceAll('ä', 'ae')
        .replaceAll('ö', 'oe')
        .replaceAll('ü', 'ue')
        .replaceAll('ß', 'ss');
    var asciiSlug = transliterated
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (asciiSlug.isEmpty) {
      asciiSlug = 'book';
    } else if (asciiSlug.length > 32) {
      asciiSlug = asciiSlug.substring(0, 32).replaceAll(RegExp(r'_+$'), '');
      if (asciiSlug.isEmpty) {
        asciiSlug = 'book';
      }
    }
    final micros = DateTime.now().microsecondsSinceEpoch;
    final seq = _customBookCounter++;
    final hexSuffix = _random
        .nextInt(0x10000)
        .toRadixString(16)
        .padLeft(4, '0');
    return 'custom_${asciiSlug}_${micros}_${seq}_$hexSuffix';
  }

  /// Formats a concise SQLite error message without swallowing the root cause.
  static String _formatDbError(String prefix, Object error) {
    var detail = error.toString().trim();
    if (detail.startsWith('DatabaseException(')) {
      detail = detail.substring('DatabaseException('.length);
      final sqlIdx = detail.indexOf(') sql ');
      if (sqlIdx >= 0) {
        detail = detail.substring(0, sqlIdx);
      } else if (detail.endsWith(')')) {
        detail = detail.substring(0, detail.length - 1);
      }
    }
    detail = detail.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (detail.length > 180) {
      detail = '${detail.substring(0, 177)}...';
    }
    return detail.isEmpty ? '$prefix.' : '$prefix: $detail';
  }

  @override
  Future<Result<List<Book>>> getBooks() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery('''
        SELECT
          b.id,
          b.book_key,
          b.title,
          b.level,
          b.sort_order,
          b.is_active,
          COUNT(l.id) AS total_count,
          COALESCE(SUM(CASE WHEN l.is_completed = 1 THEN 1 ELSE 0 END), 0) AS completed_count
        FROM ${DatabaseSchema.booksTable} b
        LEFT JOIN ${DatabaseSchema.lektionsTable} l ON l.book_id = b.id
        GROUP BY b.id
        ORDER BY b.sort_order ASC, b.id ASC
      ''');

      final books = rows
          .map(
            (row) => Book(
              id: row['id'] as int,
              bookKey: row['book_key'] as String?,
              title: row['title'] as String? ?? '',
              cefrLevel: row['level'] as String? ?? 'A2.1',
              sortOrder: row['sort_order'] as int? ?? 0,
              isActive: (row['is_active'] as int? ?? 0) == 1,
              completedCount: row['completed_count'] as int? ?? 0,
              totalCount: row['total_count'] as int? ?? 0,
            ),
          )
          .toList();
      return Success<List<Book>>(books);
    } catch (e) {
      return Err<List<Book>>(
        DatabaseFailure(
          message: _formatDbError('Failed to load textbooks', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int>> setActiveBook(int bookId) async {
    try {
      final db = await _appDatabase.database;
      final firstLektion = await db.transaction<int>((txn) async {
        await txn.update(DatabaseSchema.booksTable, <String, Object?>{
          'is_active': 0,
        });
        await txn.update(
          DatabaseSchema.booksTable,
          <String, Object?>{'is_active': 1},
          where: 'id = ?',
          whereArgs: <Object?>[bookId],
        );

        final incomplete = await txn.query(
          DatabaseSchema.lektionsTable,
          columns: const <String>['number'],
          where: 'book_id = ? AND is_completed = 0',
          whereArgs: <Object?>[bookId],
          orderBy: 'number ASC',
          limit: 1,
        );
        if (incomplete.isNotEmpty) {
          return incomplete.first['number'] as int;
        }
        final first = await txn.query(
          DatabaseSchema.lektionsTable,
          columns: const <String>['number'],
          where: 'book_id = ?',
          whereArgs: <Object?>[bookId],
          orderBy: 'number ASC',
          limit: 1,
        );
        return first.isNotEmpty ? first.first['number'] as int : 1;
      });
      return Success<int>(firstLektion);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: _formatDbError('Failed to switch active textbook', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<List<Lektion>>> getLektionsForBook(int bookId) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        '''
        SELECT
          l.id,
          l.book_id,
          l.number,
          l.title,
          l.grammar_topics_json,
          l.roleplay_scenario,
          l.is_completed,
          COUNT(v.id) AS vocab_count
        FROM ${DatabaseSchema.lektionsTable} l
        LEFT JOIN ${DatabaseSchema.bookVocabTable} v ON v.lektion_id = l.id
        WHERE l.book_id = ?
        GROUP BY l.id
        ORDER BY l.number ASC
        ''',
        <Object?>[bookId],
      );
      return Success<List<Lektion>>(rows.map(_mapLektion).toList());
    } catch (e) {
      return Err<List<Lektion>>(
        DatabaseFailure(message: 'Failed to load Lektions.', cause: e),
      );
    }
  }

  @override
  Future<Result<Lektion?>> getLektionById(int lektionId) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        '''
        SELECT
          l.id,
          l.book_id,
          l.number,
          l.title,
          l.grammar_topics_json,
          l.roleplay_scenario,
          l.is_completed,
          COUNT(v.id) AS vocab_count
        FROM ${DatabaseSchema.lektionsTable} l
        LEFT JOIN ${DatabaseSchema.bookVocabTable} v ON v.lektion_id = l.id
        WHERE l.id = ?
        GROUP BY l.id
        LIMIT 1
        ''',
        <Object?>[lektionId],
      );
      if (rows.isEmpty) {
        return const Success<Lektion?>(null);
      }
      return Success<Lektion?>(_mapLektion(rows.first));
    } catch (e) {
      return Err<Lektion?>(
        DatabaseFailure(message: 'Failed to load Lektion details.', cause: e),
      );
    }
  }

  @override
  Future<Result<Lektion?>> findLektionByNumber({
    required int bookId,
    required int number,
  }) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        '''
        SELECT
          l.id,
          l.book_id,
          l.number,
          l.title,
          l.grammar_topics_json,
          l.roleplay_scenario,
          l.is_completed,
          COUNT(v.id) AS vocab_count
        FROM ${DatabaseSchema.lektionsTable} l
        LEFT JOIN ${DatabaseSchema.bookVocabTable} v ON v.lektion_id = l.id
        WHERE l.book_id = ? AND l.number = ?
        GROUP BY l.id
        LIMIT 1
        ''',
        <Object?>[bookId, number],
      );
      if (rows.isEmpty) {
        return const Success<Lektion?>(null);
      }
      return Success<Lektion?>(_mapLektion(rows.first));
    } catch (e) {
      return Err<Lektion?>(
        DatabaseFailure(
          message: 'Failed to check existing Lektion number.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<PdfLektionSaveSummary>> saveExtractedLektion({
    required int bookId,
    required LektionPackEntry lektion,
    required LektionConflictStrategy conflictStrategy,
    required bool addToLeitner,
    required DateTime today,
  }) async {
    if (lektion.number <= 0 || lektion.title.trim().isEmpty) {
      return const Err<PdfLektionSaveSummary>(
        ValidationFailure(
          message: 'Lektion number must be positive and title cannot be empty.',
        ),
      );
    }

    try {
      final db = await _appDatabase.database;
      final todayIso = AppDateUtils.formatIsoDate(today);
      final nowUtc = today.toUtc().toIso8601String();

      final summary = await db.transaction<PdfLektionSaveSummary>((txn) async {
        final existingRows = await txn.query(
          DatabaseSchema.lektionsTable,
          where: 'book_id = ? AND number = ?',
          whereArgs: <Object?>[bookId, lektion.number],
          limit: 1,
        );

        final int lektionId;
        if (existingRows.isNotEmpty) {
          final row = existingRows.first;
          lektionId = row['id'] as int;

          if (conflictStrategy == LektionConflictStrategy.overwrite) {
            await txn.update(
              DatabaseSchema.lektionsTable,
              <String, Object?>{
                'title': lektion.title.trim(),
                'grammar_topics_json': jsonEncode(lektion.grammarTopics),
                'roleplay_scenario': lektion.roleplayScenario.trim(),
              },
              where: 'id = ?',
              whereArgs: <Object?>[lektionId],
            );
            await txn.delete(
              DatabaseSchema.bookVocabTable,
              where: 'lektion_id = ?',
              whereArgs: <Object?>[lektionId],
            );
          } else {
            // Merge strategy: deduplicate grammar topics, keep non-empty roleplay.
            final existingGrammar = _decodeGrammarTopics(
              row['grammar_topics_json'] as String?,
            );
            final mergedGrammar = <String>{
              ...existingGrammar,
              ...lektion.grammarTopics,
            }.toList();
            final existingRoleplay = (row['roleplay_scenario'] as String? ?? '')
                .trim();
            final nextRoleplay = lektion.roleplayScenario.trim().isNotEmpty
                ? lektion.roleplayScenario.trim()
                : existingRoleplay;

            await txn.update(
              DatabaseSchema.lektionsTable,
              <String, Object?>{
                'title': lektion.title.trim(),
                'grammar_topics_json': jsonEncode(mergedGrammar),
                'roleplay_scenario': nextRoleplay,
              },
              where: 'id = ?',
              whereArgs: <Object?>[lektionId],
            );
          }
        } else {
          lektionId = await txn.insert(
            DatabaseSchema.lektionsTable,
            <String, Object?>{
              'book_id': bookId,
              'number': lektion.number,
              'title': lektion.title.trim(),
              'grammar_topics_json': jsonEncode(lektion.grammarTopics),
              'roleplay_scenario': lektion.roleplayScenario.trim(),
              'is_completed': 0,
            },
          );
        }

        // Load normalized keys for strict duplicate-ignoring merge.
        final existingBookVocabRows = await txn.query(
          DatabaseSchema.bookVocabTable,
          columns: const <String>['word'],
          where: 'lektion_id = ?',
          whereArgs: <Object?>[lektionId],
        );
        final existingBookVocabKeys = existingBookVocabRows
            .map((r) => normalizeGermanWordKey(r['word'] as String? ?? ''))
            .where((k) => k.isNotEmpty)
            .toSet();

        final existingDictRows = await txn.query(
          DatabaseSchema.dictionaryEntriesTable,
          columns: const <String>['word', 'word_normalized'],
        );
        final existingDictKeys = <String>{
          for (final r in existingDictRows)
            if ((r['word_normalized'] as String? ?? '').isNotEmpty)
              normalizeGermanWordKey(r['word_normalized'] as String)
            else if ((r['word'] as String? ?? '').isNotEmpty)
              normalizeGermanWordKey(r['word'] as String),
        };

        final existingLeitnerKeys = <String>{};
        if (addToLeitner) {
          final existingLeitnerRows = await txn.query(
            DatabaseSchema.leitnerCardsTable,
            columns: const <String>['word'],
          );
          for (final r in existingLeitnerRows) {
            final key = normalizeGermanWordKey(r['word'] as String? ?? '');
            if (key.isNotEmpty) {
              existingLeitnerKeys.add(key);
            }
          }
        }

        var savedVocab = 0;
        var skippedVocab = 0;
        var dictAdded = 0;
        var leitnerAdded = 0;
        var leitnerSkipped = 0;

        for (final vocab in lektion.vocabulary) {
          final (cleanedWord, article) = _splitLeadingArticle(
            vocab.word,
            vocab.article,
          );
          final cleanedMeaning = vocab.persianMeaning.trim();
          if (cleanedWord.isEmpty || cleanedMeaning.isEmpty) {
            continue;
          }
          final normalizedKey = normalizeGermanWordKey(cleanedWord);
          if (normalizedKey.isEmpty) {
            continue;
          }
          final plural = _cleanNullable(vocab.plural);
          final verbForms = _cleanNullable(vocab.verbForms);
          final exampleDe = _cleanNullable(vocab.exampleDe);
          final exampleFa = _cleanNullable(vocab.exampleFa);

          if (existingBookVocabKeys.contains(normalizedKey)) {
            skippedVocab++;
          } else {
            final vocabRowId = await txn.insert(
              DatabaseSchema.bookVocabTable,
              <String, Object?>{
                'lektion_id': lektionId,
                'word': cleanedWord,
                'article': article,
                'plural': plural,
                'verb_forms': verbForms,
                'persian_meaning': cleanedMeaning,
                'example_de': exampleDe,
                'example_fa': exampleFa,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (vocabRowId > 0) {
              existingBookVocabKeys.add(normalizedKey);
              savedVocab++;
            } else {
              skippedVocab++;
            }
          }

          // Insert into normalized dictionary_entries (FTS5 synced if available).
          if (!existingDictKeys.contains(normalizedKey)) {
            final dictRowId = await txn.insert(
              DatabaseSchema.dictionaryEntriesTable,
              <String, Object?>{
                'word': cleanedWord,
                'word_normalized': normalizedKey,
                'article': article,
                'plural': plural,
                'verb_forms': verbForms,
                'persian_meaning': cleanedMeaning,
                'example_de': exampleDe,
                'example_fa': exampleFa,
                'source': 'imported',
                'updated_at': nowUtc,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (dictRowId > 0) {
              existingDictKeys.add(normalizedKey);
              dictAdded++;
            }
          }

          if (addToLeitner) {
            if (existingLeitnerKeys.contains(normalizedKey)) {
              leitnerSkipped++;
            } else {
              final leitnerId = await txn.insert(
                DatabaseSchema.leitnerCardsTable,
                <String, Object?>{
                  'word': cleanedWord,
                  'article': article,
                  'plural': plural,
                  'verb_forms': verbForms,
                  'persian_meaning': cleanedMeaning,
                  'example_de': exampleDe,
                  'example_fa': exampleFa,
                  'lektion_id': lektionId,
                  'box': 1,
                  'next_review_date': todayIso,
                  'created_at': nowUtc,
                },
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
              if (leitnerId > 0) {
                existingLeitnerKeys.add(normalizedKey);
                leitnerAdded++;
              } else {
                leitnerSkipped++;
              }
            }
          }
        }

        return PdfLektionSaveSummary(
          bookId: bookId,
          lektionId: lektionId,
          lektionNumber: lektion.number,
          savedVocabCount: savedVocab,
          skippedVocabCount: skippedVocab,
          dictionaryAddedCount: dictAdded,
          leitnerAddedCount: leitnerAdded,
          leitnerSkippedCount: leitnerSkipped,
        );
      });

      return Success<PdfLektionSaveSummary>(summary);
    } catch (e) {
      return Err<PdfLektionSaveSummary>(
        DatabaseFailure(
          message: _formatDbError('Failed to save extracted PDF Lektion', e),
          cause: e,
        ),
      );
    }
  }

  static String? _cleanNullable(String? value) {
    if (value == null) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<Result<void>> setLektionCompleted({
    required int lektionId,
    required bool isCompleted,
  }) async {
    try {
      final db = await _appDatabase.database;
      await db.update(
        DatabaseSchema.lektionsTable,
        <String, Object?>{'is_completed': isCompleted ? 1 : 0},
        where: 'id = ?',
        whereArgs: <Object?>[lektionId],
      );
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(message: 'Failed to update Lektion status.', cause: e),
      );
    }
  }

  @override
  Future<Result<List<BookVocabItem>>> getVocabForLektion(int lektionId) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        DatabaseSchema.bookVocabTable,
        where: 'lektion_id = ?',
        whereArgs: <Object?>[lektionId],
        orderBy: 'id ASC',
      );
      final items = rows
          .map(
            (row) => BookVocabItem(
              id: row['id'] as int,
              lektionId: row['lektion_id'] as int,
              word: row['word'] as String? ?? '',
              article: row['article'] as String?,
              plural: row['plural'] as String?,
              verbForms: row['verb_forms'] as String?,
              persianMeaning: row['persian_meaning'] as String? ?? '',
              exampleDe: row['example_de'] as String?,
              exampleFa: row['example_fa'] as String?,
            ),
          )
          .toList();
      return Success<List<BookVocabItem>>(items);
    } catch (e) {
      return Err<List<BookVocabItem>>(
        DatabaseFailure(
          message: 'Failed to load vocabulary for Lektion.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int>> importBookPack(
    CurriculumBookPack pack, {
    bool setActive = true,
  }) async {
    final db = await _appDatabase.database;
    try {
      await db.delete(
        DatabaseSchema.dismissedBundledBooksTable,
        where: 'book_key = ?',
        whereArgs: <Object?>[pack.bookKey],
      );
    } catch (_) {
      // Safe fallback if table is unavailable.
    }
    final seeded = await CurriculumSeeder.upsertBookPack(
      db,
      pack,
      activateIfFirst: true,
    );
    final bookId = seeded.valueOrNull;
    if (bookId == null) {
      return seeded;
    }
    if (setActive) {
      final activated = await setActiveBook(bookId);
      if (!activated.isSuccess) {
        return Err<int>(activated.failureOrNull!);
      }
    }
    return Success<int>(bookId);
  }

  @override
  Future<Result<int>> createCustomBook({
    required String title,
    required String cefrLevel,
    bool setActive = true,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedLevel = cefrLevel.trim();
    if (trimmedTitle.isEmpty || trimmedLevel.isEmpty) {
      return const Err<int>(
        ValidationFailure(message: 'Title and CEFR level are required.'),
      );
    }
    try {
      final db = await _appDatabase.database;
      final bookId = await db.transaction<int>((txn) async {
        final orderRows = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), 0) AS max_order '
          'FROM ${DatabaseSchema.booksTable}',
        );
        final maxOrder = orderRows.isEmpty
            ? 0
            : (orderRows.first['max_order'] as num?)?.toInt() ?? 0;

        var bookKey = generateUniqueBookKey(trimmedTitle);
        for (var attempt = 0; attempt < 5; attempt++) {
          final existing = await txn.query(
            DatabaseSchema.booksTable,
            columns: const <String>['id'],
            where: 'book_key = ?',
            whereArgs: <Object?>[bookKey],
            limit: 1,
          );
          if (existing.isEmpty) {
            break;
          }
          bookKey = generateUniqueBookKey(trimmedTitle);
        }

        if (setActive) {
          await txn.update(DatabaseSchema.booksTable, <String, Object?>{
            'is_active': 0,
          });
        }

        return txn.insert(DatabaseSchema.booksTable, <String, Object?>{
          'book_key': bookKey,
          'title': trimmedTitle,
          'level': trimmedLevel,
          'sort_order': maxOrder + 1,
          'is_active': setActive ? 1 : 0,
        });
      });
      return Success<int>(bookId);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: _formatDbError('Failed to create custom textbook', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int>> addCustomLektion({
    required int bookId,
    required int number,
    required String title,
    required List<String> grammarTopics,
    required String roleplayScenario,
  }) async {
    final trimmedTitle = title.trim();
    if (number <= 0 || trimmedTitle.isEmpty) {
      return const Err<int>(
        ValidationFailure(
          message: 'Lektion number must be positive and title is required.',
        ),
      );
    }
    try {
      final db = await _appDatabase.database;
      final id = await db.insert(
        DatabaseSchema.lektionsTable,
        <String, Object?>{
          'book_id': bookId,
          'number': number,
          'title': trimmedTitle,
          'grammar_topics_json': jsonEncode(grammarTopics),
          'roleplay_scenario': roleplayScenario.trim(),
          'is_completed': 0,
        },
      );
      return Success<int>(id);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: _formatDbError('Could not add Lektion $number', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<void>> updateBook({
    required int bookId,
    required String title,
    required String cefrLevel,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedLevel = cefrLevel.trim();
    if (trimmedTitle.isEmpty || trimmedLevel.isEmpty) {
      return const Err<void>(
        ValidationFailure(message: 'Title and CEFR level are required.'),
      );
    }
    try {
      final db = await _appDatabase.database;
      await db.update(
        DatabaseSchema.booksTable,
        <String, Object?>{'title': trimmedTitle, 'level': trimmedLevel},
        where: 'id = ?',
        whereArgs: <Object?>[bookId],
      );
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(
          message: _formatDbError('Failed to update textbook', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int?>> deleteBook(int bookId) async {
    try {
      final db = await _appDatabase.database;
      final nextActiveId = await db.transaction<int?>((txn) async {
        final rows = await txn.query(
          DatabaseSchema.booksTable,
          columns: const <String>['book_key', 'is_active'],
          where: 'id = ?',
          whereArgs: <Object?>[bookId],
          limit: 1,
        );
        if (rows.isEmpty) {
          return null;
        }
        final bookKey = (rows.first['book_key'] as String? ?? '').trim();
        final wasActive = (rows.first['is_active'] as int? ?? 0) == 1;

        if (bookKey.isNotEmpty) {
          await txn.insert(
            DatabaseSchema.dismissedBundledBooksTable,
            <String, Object?>{
              'book_key': bookKey,
              'dismissed_at': DateTime.now().toUtc().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        await txn.delete(
          DatabaseSchema.booksTable,
          where: 'id = ?',
          whereArgs: <Object?>[bookId],
        );

        final remaining = await txn.query(
          DatabaseSchema.booksTable,
          columns: const <String>['id', 'is_active'],
          orderBy: 'sort_order ASC, id ASC',
        );
        if (remaining.isEmpty) {
          return null;
        }
        final existingActive = remaining.where(
          (r) => (r['is_active'] as int? ?? 0) == 1,
        );
        if (!wasActive && existingActive.isNotEmpty) {
          return existingActive.first['id'] as int;
        }
        final newActiveId = remaining.first['id'] as int;
        await txn.update(DatabaseSchema.booksTable, <String, Object?>{
          'is_active': 0,
        });
        await txn.update(
          DatabaseSchema.booksTable,
          <String, Object?>{'is_active': 1},
          where: 'id = ?',
          whereArgs: <Object?>[newActiveId],
        );
        return newActiveId;
      });
      return Success<int?>(nextActiveId);
    } catch (e) {
      return Err<int?>(
        DatabaseFailure(
          message: _formatDbError('Failed to delete textbook', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<void>> deleteLektion(int lektionId) async {
    try {
      final db = await _appDatabase.database;
      await db.delete(
        DatabaseSchema.lektionsTable,
        where: 'id = ?',
        whereArgs: <Object?>[lektionId],
      );
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(
          message: _formatDbError('Failed to delete Lektion', e),
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<StudyCurriculumContext>> getStudyCurriculumContext(
    int currentLektionNumber,
  ) async {
    try {
      final booksResult = await getBooks();
      final books = booksResult.valueOrNull;
      if (books == null) {
        return Err<StudyCurriculumContext>(booksResult.failureOrNull!);
      }
      if (books.isEmpty) {
        return const Success<StudyCurriculumContext>(
          StudyCurriculumContext(
            activeBookTitle: 'Menschen A2.1',
            cefrLevel: 'A2.1',
            currentLektionNumber: 1,
            grammarTopics: <String>[],
            keyVocabulary: <String>[],
            masteredPriorBooks: <String>[],
          ),
        );
      }

      final activeBook = books.firstWhere(
        (book) => book.isActive,
        orElse: () => books.first,
      );

      final masteredPriorBooks = books
          .where(
            (book) =>
                book.id != activeBook.id &&
                book.sortOrder <= activeBook.sortOrder &&
                book.isFullyCompleted,
          )
          .map((book) => '${book.title} (${book.cefrLevel})')
          .toList();

      final db = await _appDatabase.database;
      final lektionRows = await db.query(
        DatabaseSchema.lektionsTable,
        where: 'book_id = ? AND number <= ?',
        whereArgs: <Object?>[activeBook.id, currentLektionNumber],
        orderBy: 'number ASC',
      );

      final grammarSet = <String>{};
      final lektionIds = <int>[];
      for (final row in lektionRows) {
        lektionIds.add(row['id'] as int);
        for (final topic in _decodeGrammarTopics(
          row['grammar_topics_json'] as String?,
        )) {
          grammarSet.add(topic);
        }
      }

      final vocabList = <String>[];
      if (lektionIds.isNotEmpty) {
        final placeholders = List<String>.filled(
          lektionIds.length,
          '?',
        ).join(',');
        final vocabRows = await db.rawQuery(
          'SELECT word, article FROM ${DatabaseSchema.bookVocabTable} '
          'WHERE lektion_id IN ($placeholders) ORDER BY id ASC',
          lektionIds,
        );
        for (final row in vocabRows) {
          final word = row['word'] as String? ?? '';
          final article = row['article'] as String?;
          if (word.isNotEmpty) {
            vocabList.add(
              article == null || article.isEmpty ? word : '$article $word',
            );
          }
        }
      }

      return Success<StudyCurriculumContext>(
        StudyCurriculumContext(
          activeBookTitle: activeBook.title,
          cefrLevel: activeBook.cefrLevel,
          currentLektionNumber: currentLektionNumber,
          grammarTopics: grammarSet.toList(),
          keyVocabulary: vocabList,
          masteredPriorBooks: masteredPriorBooks,
        ),
      );
    } catch (e) {
      return Err<StudyCurriculumContext>(
        DatabaseFailure(
          message: 'Failed to build study curriculum context.',
          cause: e,
        ),
      );
    }
  }

  Lektion _mapLektion(Map<String, Object?> row) {
    return Lektion(
      id: row['id'] as int,
      bookId: row['book_id'] as int,
      number: row['number'] as int? ?? 1,
      title: row['title'] as String? ?? '',
      grammarTopics: _decodeGrammarTopics(
        row['grammar_topics_json'] as String?,
      ),
      roleplayScenario: row['roleplay_scenario'] as String? ?? '',
      isCompleted: (row['is_completed'] as int? ?? 0) == 1,
      vocabCount: row['vocab_count'] as int? ?? 0,
    );
  }

  List<String> _decodeGrammarTopics(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const <String>[];
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        return decoded.whereType<String>().toList();
      }
    } catch (_) {
      // Ignore malformed JSON gracefully.
    }
    return const <String>[];
  }
}
