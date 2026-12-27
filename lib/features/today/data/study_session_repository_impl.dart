import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../domain/entities/study_session.dart';
import '../domain/repositories/study_session_repository.dart';
import 'study_session_dto.dart';

/// SQLite-backed implementation of [StudySessionRepository].
class StudySessionRepositoryImpl implements StudySessionRepository {
  const StudySessionRepositoryImpl(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<Result<int>> insertSession(StudySession session) async {
    try {
      final db = await _appDatabase.database;
      final id = await db.insert(
        DatabaseSchema.studySessionsTable,
        StudySessionDto.toMap(session),
      );
      return Success<int>(id);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(message: 'Failed to save study session.', cause: e),
      );
    }
  }

  @override
  Future<Result<int>> getTotalSecondsForDate(String isoDate) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        'SELECT COALESCE(SUM(duration_seconds), 0) AS total '
        'FROM ${DatabaseSchema.studySessionsTable} WHERE date = ?',
        <Object?>[isoDate],
      );
      final total = rows.first['total'] as int? ?? 0;
      return Success<int>(total);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: 'Failed to load daily study duration.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<Set<String>>> getDistinctStudyDates() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        'SELECT DISTINCT date FROM ${DatabaseSchema.studySessionsTable} '
        'WHERE duration_seconds > 0',
      );
      final dates = rows
          .map((row) => row['date'] as String?)
          .whereType<String>()
          .toSet();
      return Success<Set<String>>(dates);
    } catch (e) {
      return Err<Set<String>>(
        DatabaseFailure(message: 'Failed to load study history.', cause: e),
      );
    }
  }

  @override
  Future<Result<List<StudySession>>> getSessionsForDateRange({
    required String startIso,
    required String endIso,
  }) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        DatabaseSchema.studySessionsTable,
        where: 'date >= ? AND date <= ?',
        whereArgs: <Object?>[startIso, endIso],
        orderBy: 'started_at DESC',
      );
      return Success<List<StudySession>>(
        rows.map(StudySessionDto.fromMap).toList(),
      );
    } catch (e) {
      return Err<List<StudySession>>(
        DatabaseFailure(
          message: 'Failed to load sessions for date range.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<int>> getDueLeitnerCount(String todayIso) async {
    try {
      final db = await _appDatabase.database;
      final count =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${DatabaseSchema.leitnerCardsTable} '
              'WHERE next_review_date <= ?',
              <Object?>[todayIso],
            ),
          ) ??
          0;
      return Success<int>(count);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: 'Failed to count due Leitner cards.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<ActiveBookSummary>> getActiveBookSummary(
    int currentLektionNumber,
  ) async {
    try {
      final db = await _appDatabase.database;
      final books = await db.query(
        DatabaseSchema.booksTable,
        where: 'is_active = 1',
        limit: 1,
      );
      if (books.isEmpty) {
        return const Success<ActiveBookSummary>(
          ActiveBookSummary(
            bookTitle: 'Menschen A2.1',
            bookLevel: 'A2.1',
            lektionNumber: 1,
            lektionTitle: 'Was für ein Mensch ist er?',
            completedCount: 0,
            totalCount: 12,
          ),
        );
      }

      final book = books.first;
      final bookId = book['id'] as int;
      final lektions = await db.query(
        DatabaseSchema.lektionsTable,
        where: 'book_id = ?',
        whereArgs: <Object?>[bookId],
        orderBy: 'number ASC',
      );

      final completedCount = lektions
          .where((row) => (row['is_completed'] as int? ?? 0) == 1)
          .length;

      Map<String, Object?>? currentRow;
      for (final row in lektions) {
        if ((row['number'] as int?) == currentLektionNumber) {
          currentRow = row;
          break;
        }
      }
      currentRow ??= lektions.isNotEmpty ? lektions.first : null;

      return Success<ActiveBookSummary>(
        ActiveBookSummary(
          bookTitle: book['title'] as String? ?? 'Menschen A2.1',
          bookLevel: book['level'] as String? ?? 'A2.1',
          lektionNumber: currentRow?['number'] as int? ?? 1,
          lektionTitle:
              currentRow?['title'] as String? ?? 'Was für ein Mensch ist er?',
          completedCount: completedCount,
          totalCount: lektions.length,
        ),
      );
    } catch (e) {
      return Err<ActiveBookSummary>(
        DatabaseFailure(
          message: 'Failed to load active book summary.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<List<LektionSummary>>> getActiveBookLektions() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        'SELECT l.id, l.number, l.title, l.is_completed '
        'FROM ${DatabaseSchema.lektionsTable} l '
        'INNER JOIN ${DatabaseSchema.booksTable} b ON l.book_id = b.id '
        'WHERE b.is_active = 1 '
        'ORDER BY l.number ASC',
      );
      final list = rows
          .map(
            (row) => LektionSummary(
              id: row['id'] as int? ?? 0,
              number: row['number'] as int? ?? 1,
              title: row['title'] as String? ?? '',
              isCompleted: (row['is_completed'] as int? ?? 0) == 1,
            ),
          )
          .toList();
      return Success<List<LektionSummary>>(list);
    } catch (e) {
      return Err<List<LektionSummary>>(
        DatabaseFailure(message: 'Failed to load Lektions list.', cause: e),
      );
    }
  }

  @override
  Future<Result<int>> getDictionaryWordCount() async {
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
          message: 'Failed to count dictionary entries.',
          cause: e,
        ),
      );
    }
  }
}
