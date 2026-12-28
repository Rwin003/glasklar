import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/utils/german_text_normalizer.dart';
import '../domain/entities/backup_payload.dart';
import '../domain/services/backup_service.dart';

/// SQLite + SharedPreferences implementation of [BackupService].
class BackupServiceImpl implements BackupService {
  const BackupServiceImpl({
    required this._appDatabase,
    required this._preferences,
  });

  final AppDatabase _appDatabase;
  final PreferencesService _preferences;

  @override
  Future<Result<String>> exportBackupJson() async {
    try {
      final db = await _appDatabase.database;

      final books = await db.query(
        DatabaseSchema.booksTable,
        orderBy: 'sort_order ASC, id ASC',
      );
      final lektions = await db.rawQuery('''
        SELECT
          l.*,
          b.book_key AS book_key,
          b.title AS book_title
        FROM ${DatabaseSchema.lektionsTable} l
        INNER JOIN ${DatabaseSchema.booksTable} b ON l.book_id = b.id
        ORDER BY b.sort_order ASC, l.number ASC
      ''');

      final leitnerCards = await db.rawQuery('''
        SELECT
          c.*,
          l.number AS lektion_number,
          b.book_key AS book_key,
          b.title AS book_title
        FROM ${DatabaseSchema.leitnerCardsTable} c
        LEFT JOIN ${DatabaseSchema.lektionsTable} l ON c.lektion_id = l.id
        LEFT JOIN ${DatabaseSchema.booksTable} b ON l.book_id = b.id
        ORDER BY c.id ASC
      ''');

      final studySessions = await db.query(
        DatabaseSchema.studySessionsTable,
        orderBy: 'id ASC',
      );
      final weeklyExams = await db.query(
        DatabaseSchema.weeklyExamsTable,
        orderBy: 'id ASC',
      );
      final weaknesses = await db.query(
        DatabaseSchema.weaknessesTable,
        orderBy: 'id ASC',
      );
      final cachedDictionary = await db.query(
        DatabaseSchema.dictionaryEntriesTable,
        where: 'source = ?',
        whereArgs: const <Object?>['ai_cache'],
        orderBy: 'id ASC',
      );

      final payload = <String, Object?>{
        'schemaVersion': kBackupSchemaVersion,
        'app': AppConstants.appName,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        // Non-sensitive preferences only — Gemini API key is NEVER exported.
        'preferences': <String, Object?>{
          'dailyGoalMinutes': _preferences.dailyGoalMinutes,
          'ttsSpeed': _preferences.ttsSpeed,
          'currentLektionNumber': _preferences.currentLektionNumber,
          'geminiModel': _preferences.geminiModel,
          'dailyReminderEnabled': _preferences.dailyReminderEnabled,
          'dailyReminderHour': _preferences.dailyReminderHour,
          'dailyReminderMinute': _preferences.dailyReminderMinute,
          'weeklyExamReminderEnabled': _preferences.weeklyExamReminderEnabled,
        },
        'books': books,
        'lektions': lektions,
        'leitner_cards': leitnerCards,
        'study_sessions': studySessions,
        'weekly_exams': weeklyExams,
        'weaknesses': weaknesses,
        'cached_dictionary': cachedDictionary,
      };

      const encoder = JsonEncoder.withIndent('  ');
      return Success<String>(encoder.convert(payload));
    } catch (e) {
      return Err<String>(
        DatabaseFailure(message: 'Failed to export backup JSON.', cause: e),
      );
    }
  }

  @override
  Future<Result<BackupRestoreSummary>> restoreBackupJson(String rawJson) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (e) {
      return Err<BackupRestoreSummary>(
        ValidationFailure(message: 'Invalid backup JSON: ${e.message}'),
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return const Err<BackupRestoreSummary>(
        ValidationFailure(message: 'Backup file root must be a JSON object.'),
      );
    }

    final version = decoded['schemaVersion'];
    if (version is! int || version != kBackupSchemaVersion) {
      return Err<BackupRestoreSummary>(
        ValidationFailure(
          message:
              'Unsupported backup schemaVersion "$version". Expected $kBackupSchemaVersion.',
        ),
      );
    }

    final books = _asMapList(decoded['books']);
    final lektions = _asMapList(decoded['lektions']);
    final leitnerCards = _asMapList(decoded['leitner_cards']);
    final studySessions = _asMapList(decoded['study_sessions']);
    final weeklyExams = _asMapList(decoded['weekly_exams']);
    final weaknesses = _asMapList(decoded['weaknesses']);
    final cachedDict = _asMapList(decoded['cached_dictionary']);

    if (books == null ||
        lektions == null ||
        leitnerCards == null ||
        studySessions == null ||
        weeklyExams == null ||
        weaknesses == null ||
        cachedDict == null) {
      return const Err<BackupRestoreSummary>(
        ValidationFailure(
          message: 'Backup file is missing one or more required data arrays.',
        ),
      );
    }

    try {
      final db = await _appDatabase.database;

      final summary = await db.transaction<BackupRestoreSummary>((txn) async {
        // 1. Upsert books and map (bookKey/title) -> local book ID.
        final bookIdMap = <String, int>{};
        for (final row in books) {
          final title = (row['title'] as String? ?? '').trim();
          final level = (row['level'] as String? ?? 'A2.1').trim();
          if (title.isEmpty) {
            continue;
          }
          final bookKey = _nullableString(row['book_key']);
          final sortOrder = row['sort_order'] as int? ?? 0;
          final isActive = (row['is_active'] as int? ?? 0) == 1 ? 1 : 0;

          final existing = await txn.query(
            DatabaseSchema.booksTable,
            columns: const <String>['id'],
            where: bookKey != null ? 'book_key = ? OR title = ?' : 'title = ?',
            whereArgs: bookKey != null
                ? <Object?>[bookKey, title]
                : <Object?>[title],
            limit: 1,
          );

          final int bookId;
          if (existing.isNotEmpty) {
            bookId = existing.first['id'] as int;
            await txn.update(
              DatabaseSchema.booksTable,
              <String, Object?>{
                'book_key': bookKey,
                'title': title,
                'level': level,
                'sort_order': sortOrder,
                'is_active': isActive,
              },
              where: 'id = ?',
              whereArgs: <Object?>[bookId],
            );
          } else {
            bookId = await txn.insert(
              DatabaseSchema.booksTable,
              <String, Object?>{
                'book_key': bookKey,
                'title': title,
                'level': level,
                'sort_order': sortOrder,
                'is_active': isActive,
              },
            );
          }
          if (bookKey != null) {
            bookIdMap['key:$bookKey'] = bookId;
          }
          bookIdMap['title:$title'] = bookId;
        }

        // 2. Restore Lektions and completion flags, building (bookId, number) -> lektionId map.
        final lektionIdMap = <String, int>{};
        for (final row in lektions) {
          final bookKey = _nullableString(row['book_key']);
          final bookTitle = _nullableString(row['book_title']);
          final resolvedBookId =
              (bookKey != null ? bookIdMap['key:$bookKey'] : null) ??
              (bookTitle != null ? bookIdMap['title:$bookTitle'] : null);
          final number = row['number'] as int?;
          final title = (row['title'] as String? ?? '').trim();
          if (resolvedBookId == null || number == null || title.isEmpty) {
            continue;
          }
          final isCompleted = (row['is_completed'] as int? ?? 0) == 1 ? 1 : 0;
          final existing = await txn.query(
            DatabaseSchema.lektionsTable,
            columns: const <String>['id'],
            where: 'book_id = ? AND number = ?',
            whereArgs: <Object?>[resolvedBookId, number],
            limit: 1,
          );
          final int lektionId;
          if (existing.isNotEmpty) {
            lektionId = existing.first['id'] as int;
            await txn.update(
              DatabaseSchema.lektionsTable,
              <String, Object?>{
                'title': title,
                'grammar_topics_json':
                    row['grammar_topics_json'] as String? ?? '[]',
                'roleplay_scenario': row['roleplay_scenario'] as String? ?? '',
                'is_completed': isCompleted,
              },
              where: 'id = ?',
              whereArgs: <Object?>[lektionId],
            );
          } else {
            lektionId = await txn.insert(
              DatabaseSchema.lektionsTable,
              <String, Object?>{
                'book_id': resolvedBookId,
                'number': number,
                'title': title,
                'grammar_topics_json':
                    row['grammar_topics_json'] as String? ?? '[]',
                'roleplay_scenario': row['roleplay_scenario'] as String? ?? '',
                'is_completed': isCompleted,
              },
            );
          }
          lektionIdMap['$resolvedBookId:$number'] = lektionId;
        }

        // 3. Replace user progress tables cleanly.
        await txn.delete(DatabaseSchema.leitnerCardsTable);
        var restoredCards = 0;
        for (final row in leitnerCards) {
          final word = (row['word'] as String? ?? '').trim();
          final meaning = (row['persian_meaning'] as String? ?? '').trim();
          if (word.isEmpty || meaning.isEmpty) {
            continue;
          }
          final bookKey = _nullableString(row['book_key']);
          final bookTitle = _nullableString(row['book_title']);
          final lektionNumber = row['lektion_number'] as int?;
          final resolvedBookId =
              (bookKey != null ? bookIdMap['key:$bookKey'] : null) ??
              (bookTitle != null ? bookIdMap['title:$bookTitle'] : null);
          final resolvedLektionId =
              (resolvedBookId != null && lektionNumber != null)
              ? lektionIdMap['$resolvedBookId:$lektionNumber']
              : null;

          final inserted = await txn.insert(
            DatabaseSchema.leitnerCardsTable,
            <String, Object?>{
              'word': word,
              'article': _nullableString(row['article']),
              'plural': _nullableString(row['plural']),
              'verb_forms': _nullableString(row['verb_forms']),
              'persian_meaning': meaning,
              'example_de': _nullableString(row['example_de']),
              'example_fa': _nullableString(row['example_fa']),
              'lektion_id': resolvedLektionId,
              'box': (row['box'] as int? ?? 1).clamp(1, 5),
              'next_review_date':
                  row['next_review_date'] as String? ?? '2026-01-01',
              'created_at':
                  row['created_at'] as String? ??
                  DateTime.now().toUtc().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (inserted > 0) {
            restoredCards++;
          }
        }

        await txn.delete(DatabaseSchema.studySessionsTable);
        var restoredSessions = 0;
        for (final row in studySessions) {
          final date = row['date'] as String?;
          final duration = row['duration_seconds'] as int?;
          if (date == null || duration == null || duration < 0) {
            continue;
          }
          await txn.insert(DatabaseSchema.studySessionsTable, <String, Object?>{
            'date': date,
            'started_at':
                row['started_at'] as String? ??
                DateTime.now().toUtc().toIso8601String(),
            'duration_seconds': duration,
            'category': row['category'] as String? ?? 'book',
          });
          restoredSessions++;
        }

        await txn.delete(DatabaseSchema.weeklyExamsTable);
        var restoredExams = 0;
        for (final row in weeklyExams) {
          await txn.insert(DatabaseSchema.weeklyExamsTable, <String, Object?>{
            'date': row['date'] as String? ?? '',
            'up_to_lektion': row['up_to_lektion'] as int? ?? 1,
            'lesen_score': row['lesen_score'] as int? ?? 0,
            'hoeren_score': row['hoeren_score'] as int? ?? 0,
            'schreiben_score': row['schreiben_score'] as int? ?? 0,
            'sprechen_score': row['sprechen_score'] as int? ?? 0,
            'details_json': row['details_json'] as String? ?? '{}',
          });
          restoredExams++;
        }

        await txn.delete(DatabaseSchema.weaknessesTable);
        var restoredWeaknesses = 0;
        for (final row in weaknesses) {
          final tag = (row['tag'] as String? ?? '').trim();
          if (tag.isEmpty) {
            continue;
          }
          await txn.insert(DatabaseSchema.weaknessesTable, <String, Object?>{
            'tag': tag,
            'description_fa': row['description_fa'] as String? ?? '',
            'occurrence_count': row['occurrence_count'] as int? ?? 1,
            'last_seen':
                row['last_seen'] as String? ??
                DateTime.now().toUtc().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          restoredWeaknesses++;
        }

        // 4. Upsert cached AI dictionary entries (triggers keep FTS5 in sync).
        var restoredCached = 0;
        for (final row in cachedDict) {
          final word = (row['word'] as String? ?? '').trim();
          final meaning = (row['persian_meaning'] as String? ?? '').trim();
          if (word.isEmpty || meaning.isEmpty) {
            continue;
          }
          final article = _nullableString(row['article']);
          final existing = await txn.query(
            DatabaseSchema.dictionaryEntriesTable,
            columns: const <String>['id'],
            where: "LOWER(word) = LOWER(?) AND COALESCE(article, '') = ?",
            whereArgs: <Object?>[word, article ?? ''],
            limit: 1,
          );
          final payload = <String, Object?>{
            'word': word,
            'word_normalized': GermanTextNormalizer.normalize(word),
            'article': article,
            'plural': _nullableString(row['plural']),
            'verb_forms': _nullableString(row['verb_forms']),
            'persian_meaning': meaning,
            'example_de': _nullableString(row['example_de']),
            'example_fa': _nullableString(row['example_fa']),
            'source': 'ai_cache',
            'updated_at':
                row['updated_at'] as String? ??
                DateTime.now().toUtc().toIso8601String(),
          };
          if (existing.isNotEmpty) {
            await txn.update(
              DatabaseSchema.dictionaryEntriesTable,
              payload,
              where: 'id = ?',
              whereArgs: <Object?>[existing.first['id']],
            );
          } else {
            await txn.insert(DatabaseSchema.dictionaryEntriesTable, payload);
          }
          restoredCached++;
        }

        return BackupRestoreSummary(
          booksCount: books.length,
          leitnerCardsCount: restoredCards,
          studySessionsCount: restoredSessions,
          weeklyExamsCount: restoredExams,
          weaknessesCount: restoredWeaknesses,
          cachedDictionaryCount: restoredCached,
        );
      });

      // 5. Restore non-sensitive preferences.
      final prefsMap = decoded['preferences'];
      if (prefsMap is Map<String, dynamic>) {
        final goal = prefsMap['dailyGoalMinutes'];
        if (goal is int) {
          await _preferences.setDailyGoalMinutes(
            goal.clamp(
              AppConstants.minDailyGoalMinutes,
              AppConstants.maxDailyGoalMinutes,
            ),
          );
        }
        final speed = prefsMap['ttsSpeed'];
        if (speed is num) {
          await _preferences.setTtsSpeed(speed.toDouble().clamp(0.5, 1.25));
        }
        final lektion = prefsMap['currentLektionNumber'];
        if (lektion is int && lektion > 0) {
          await _preferences.setCurrentLektionNumber(lektion);
        }
        final model = prefsMap['geminiModel'];
        if (model is String && model.trim().isNotEmpty) {
          await _preferences.setGeminiModel(model.trim());
        }
        final dailyEnabled = prefsMap['dailyReminderEnabled'];
        if (dailyEnabled is bool) {
          await _preferences.setDailyReminderEnabled(dailyEnabled);
        }
        final dailyHour = prefsMap['dailyReminderHour'];
        final dailyMinute = prefsMap['dailyReminderMinute'];
        if (dailyHour is int && dailyMinute is int) {
          await _preferences.setDailyReminderTime(
            hour: dailyHour,
            minute: dailyMinute,
          );
        }
        final weeklyEnabled = prefsMap['weeklyExamReminderEnabled'];
        if (weeklyEnabled is bool) {
          await _preferences.setWeeklyExamReminderEnabled(weeklyEnabled);
        }
      }

      return Success<BackupRestoreSummary>(summary);
    } catch (e) {
      return Err<BackupRestoreSummary>(
        DatabaseFailure(message: 'Failed to restore backup archive.', cause: e),
      );
    }
  }

  List<Map<String, dynamic>>? _asMapList(Object? value) {
    if (value is! List) {
      return null;
    }
    final result = <Map<String, dynamic>>[];
    for (final item in value) {
      if (item is Map<String, dynamic>) {
        result.add(item);
      } else {
        return null;
      }
    }
    return result;
  }

  static String? _nullableString(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
