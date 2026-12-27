import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/utils/date_utils.dart';
import '../domain/entities/leitner_card.dart';
import '../domain/repositories/leitner_repository.dart';
import '../domain/services/leitner_srs_scheduler.dart';
import 'leitner_card_dto.dart';

/// SQLite-backed implementation of [LeitnerRepository].
class LeitnerRepositoryImpl implements LeitnerRepository {
  const LeitnerRepositoryImpl(this._appDatabase);

  final AppDatabase _appDatabase;

  static const String _joinedSelect =
      '''
    SELECT
      c.*,
      l.number AS lektion_number,
      l.book_id AS book_id,
      b.title AS book_title
    FROM ${DatabaseSchema.leitnerCardsTable} c
    LEFT JOIN ${DatabaseSchema.lektionsTable} l ON c.lektion_id = l.id
    LEFT JOIN ${DatabaseSchema.booksTable} b ON l.book_id = b.id
  ''';

  @override
  Future<Result<List<LeitnerBoxSummary>>> getBoxSummaries(
    String todayIso,
  ) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery(
        '''
        SELECT
          box,
          COUNT(*) AS total_count,
          COALESCE(SUM(CASE WHEN next_review_date <= ? THEN 1 ELSE 0 END), 0) AS due_count
        FROM ${DatabaseSchema.leitnerCardsTable}
        GROUP BY box
        ''',
        <Object?>[todayIso],
      );

      final byBox = <int, (int, int)>{};
      for (final row in rows) {
        final box = row['box'] as int? ?? 1;
        final total = row['total_count'] as int? ?? 0;
        final due = row['due_count'] as int? ?? 0;
        byBox[box] = (total, due);
      }

      final summaries = List<LeitnerBoxSummary>.generate(5, (index) {
        final box = index + 1;
        final counts = byBox[box] ?? (0, 0);
        return LeitnerBoxSummary(
          box: box,
          intervalDays: LeitnerSrsScheduler.intervalDaysForBox(box),
          totalCount: counts.$1,
          dueCount: counts.$2,
        );
      });

      return Success<List<LeitnerBoxSummary>>(summaries);
    } catch (e) {
      return Err<List<LeitnerBoxSummary>>(
        DatabaseFailure(
          message: 'Failed to load Leitner box summaries.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<List<LeitnerCard>>> getCards({
    int? bookId,
    int? lektionId,
    int? box,
  }) async {
    try {
      final db = await _appDatabase.database;
      final conditions = <String>[];
      final args = <Object?>[];

      if (bookId != null) {
        conditions.add('l.book_id = ?');
        args.add(bookId);
      }
      if (lektionId != null) {
        conditions.add('c.lektion_id = ?');
        args.add(lektionId);
      }
      if (box != null) {
        conditions.add('c.box = ?');
        args.add(box);
      }

      final whereClause = conditions.isEmpty
          ? ''
          : 'WHERE ${conditions.join(' AND ')}';
      final rows = await db.rawQuery(
        '$_joinedSelect $whereClause ORDER BY c.next_review_date ASC, c.id DESC',
        args,
      );
      return Success<List<LeitnerCard>>(
        rows.map(LeitnerCardDto.fromMap).toList(),
      );
    } catch (e) {
      return Err<List<LeitnerCard>>(
        DatabaseFailure(
          message: 'Failed to load Leitner flashcards.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<List<LeitnerCard>>> getDueCards({
    required String todayIso,
    int? box,
  }) async {
    try {
      final db = await _appDatabase.database;
      final conditions = <String>['c.next_review_date <= ?'];
      final args = <Object?>[todayIso];
      if (box != null) {
        conditions.add('c.box = ?');
        args.add(box);
      }
      final rows = await db.rawQuery(
        '$_joinedSelect WHERE ${conditions.join(' AND ')} '
        'ORDER BY c.box ASC, c.next_review_date ASC, c.id ASC',
        args,
      );
      return Success<List<LeitnerCard>>(
        rows.map(LeitnerCardDto.fromMap).toList(),
      );
    } catch (e) {
      return Err<List<LeitnerCard>>(
        DatabaseFailure(message: 'Failed to load due flashcards.', cause: e),
      );
    }
  }

  @override
  Future<Result<int>> addCard(LeitnerCard card) async {
    if (card.word.trim().isEmpty || card.persianMeaning.trim().isEmpty) {
      return const Err<int>(
        ValidationFailure(
          message: 'German word and Persian meaning are required.',
        ),
      );
    }
    try {
      final db = await _appDatabase.database;
      final id = await db.insert(
        DatabaseSchema.leitnerCardsTable,
        LeitnerCardDto.toMap(card),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (id == 0) {
        return const Err<int>(
          ValidationFailure(message: 'This word already exists in Leitner.'),
        );
      }
      return Success<int>(id);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(message: 'Failed to add flashcard.', cause: e),
      );
    }
  }

  @override
  Future<Result<void>> updateCard(LeitnerCard card) async {
    if (card.id == null) {
      return const Err<void>(
        ValidationFailure(message: 'Card ID is required to update.'),
      );
    }
    try {
      final db = await _appDatabase.database;
      await db.update(
        DatabaseSchema.leitnerCardsTable,
        LeitnerCardDto.toMap(card),
        where: 'id = ?',
        whereArgs: <Object?>[card.id],
      );
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(message: 'Failed to update flashcard.', cause: e),
      );
    }
  }

  @override
  Future<Result<void>> deleteCard(int cardId) async {
    try {
      final db = await _appDatabase.database;
      await db.delete(
        DatabaseSchema.leitnerCardsTable,
        where: 'id = ?',
        whereArgs: <Object?>[cardId],
      );
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(message: 'Failed to delete flashcard.', cause: e),
      );
    }
  }

  @override
  Future<Result<LeitnerCard>> applyReview({
    required LeitnerCard card,
    required bool known,
    required DateTime today,
  }) async {
    if (card.id == null) {
      return const Err<LeitnerCard>(
        ValidationFailure(message: 'Card ID is required to record review.'),
      );
    }
    final updated = LeitnerSrsScheduler.scheduleReview(
      card: card,
      known: known,
      today: today,
    );
    try {
      final db = await _appDatabase.database;
      await db.update(
        DatabaseSchema.leitnerCardsTable,
        <String, Object?>{
          'box': updated.box,
          'next_review_date': updated.nextReviewDate,
        },
        where: 'id = ?',
        whereArgs: <Object?>[card.id],
      );
      return Success<LeitnerCard>(updated);
    } catch (e) {
      return Err<LeitnerCard>(
        DatabaseFailure(message: 'Failed to save review progress.', cause: e),
      );
    }
  }

  @override
  Future<Result<LeitnerImportResult>> importLektionVocab({
    required int lektionId,
    required DateTime today,
  }) async {
    try {
      final db = await _appDatabase.database;
      final todayIso = AppDateUtils.formatIsoDate(today);
      final createdAt = today.toUtc().toIso8601String();

      final result = await db.transaction<LeitnerImportResult>((txn) async {
        final vocabRows = await txn.query(
          DatabaseSchema.bookVocabTable,
          where: 'lektion_id = ?',
          whereArgs: <Object?>[lektionId],
          orderBy: 'id ASC',
        );

        var added = 0;
        var skipped = 0;

        for (final row in vocabRows) {
          final insertedId = await txn.insert(
            DatabaseSchema.leitnerCardsTable,
            <String, Object?>{
              'word': (row['word'] as String? ?? '').trim(),
              'article': row['article'] as String?,
              'plural': row['plural'] as String?,
              'verb_forms': row['verb_forms'] as String?,
              'persian_meaning': (row['persian_meaning'] as String? ?? '')
                  .trim(),
              'example_de': row['example_de'] as String?,
              'example_fa': row['example_fa'] as String?,
              'lektion_id': lektionId,
              'box': 1,
              'next_review_date': todayIso,
              'created_at': createdAt,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (insertedId > 0) {
            added++;
          } else {
            skipped++;
          }
        }

        return LeitnerImportResult(addedCount: added, skippedCount: skipped);
      });

      return Success<LeitnerImportResult>(result);
    } catch (e) {
      return Err<LeitnerImportResult>(
        DatabaseFailure(
          message: 'Failed to import Lektion vocabulary into Leitner.',
          cause: e,
        ),
      );
    }
  }
}
