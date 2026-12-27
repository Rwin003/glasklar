import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/german_article_helper.dart';
import '../../vocab/domain/entities/leitner_card.dart';
import '../domain/entities/roleplay_models.dart';
import '../domain/entities/weekly_exam_models.dart';
import '../domain/repositories/practice_repository.dart';

/// SQLite-backed implementation of [PracticeRepository].
class PracticeRepositoryImpl implements PracticeRepository {
  const PracticeRepositoryImpl(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Future<Result<int>> insertExam(WeeklyExamRecord exam) async {
    try {
      final db = await _appDatabase.database;
      final id = await db.insert(
        DatabaseSchema.weeklyExamsTable,
        <String, Object?>{
          'date': exam.date,
          'up_to_lektion': exam.upToLektion,
          'lesen_score': exam.lesenScore.clamp(0, 100),
          'hoeren_score': exam.hoerenScore.clamp(0, 100),
          'schreiben_score': exam.schreibenScore.clamp(0, 100),
          'sprechen_score': exam.sprechenScore.clamp(0, 100),
          'details_json': exam.detailsJson,
        },
      );
      return Success<int>(id);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(message: 'Failed to save weekly exam.', cause: e),
      );
    }
  }

  @override
  Future<Result<List<WeeklyExamRecord>>> getRecentExams({
    int limit = 10,
  }) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        DatabaseSchema.weeklyExamsTable,
        orderBy: 'date DESC, id DESC',
        limit: limit,
      );
      return Success<List<WeeklyExamRecord>>(rows.map(_mapExam).toList());
    } catch (e) {
      return Err<List<WeeklyExamRecord>>(
        DatabaseFailure(message: 'Failed to load recent exams.', cause: e),
      );
    }
  }

  @override
  Future<Result<List<WeeklyExamRecord>>> getAllExams() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        DatabaseSchema.weeklyExamsTable,
        orderBy: 'date ASC, id ASC',
      );
      return Success<List<WeeklyExamRecord>>(rows.map(_mapExam).toList());
    } catch (e) {
      return Err<List<WeeklyExamRecord>>(
        DatabaseFailure(message: 'Failed to load exam history.', cause: e),
      );
    }
  }

  @override
  Future<Result<void>> upsertWeaknesses(
    List<DetectedWeakness> weaknesses, {
    required DateTime today,
  }) async {
    if (weaknesses.isEmpty) {
      return const Success<void>(null);
    }
    try {
      final db = await _appDatabase.database;
      final dateIso = AppDateUtils.formatIsoDate(today);
      await db.transaction((txn) async {
        for (final item in weaknesses) {
          final tag = item.tag.trim().toLowerCase();
          final tip = item.descriptionFa.trim();
          if (tag.isEmpty || tip.isEmpty) {
            continue;
          }
          await txn.rawInsert(
            '''
            INSERT INTO ${DatabaseSchema.weaknessesTable} (
              tag, description_fa, occurrence_count, last_seen
            ) VALUES (?, ?, 1, ?)
            ON CONFLICT(tag) DO UPDATE SET
              occurrence_count = occurrence_count + 1,
              description_fa = excluded.description_fa,
              last_seen = excluded.last_seen
            ''',
            <Object?>[tag, tip, dateIso],
          );
        }
      });
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(
          message: 'Failed to update weakness tracker.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<List<WeaknessRecord>>> getRankedWeaknesses() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        DatabaseSchema.weaknessesTable,
        orderBy: 'occurrence_count DESC, last_seen DESC, id DESC',
      );
      final list = rows
          .map(
            (row) => WeaknessRecord(
              id: row['id'] as int,
              tag: row['tag'] as String? ?? '',
              descriptionFa: row['description_fa'] as String? ?? '',
              occurrenceCount: row['occurrence_count'] as int? ?? 1,
              lastSeen: row['last_seen'] as String? ?? '',
            ),
          )
          .toList();
      return Success<List<WeaknessRecord>>(list);
    } catch (e) {
      return Err<List<WeaknessRecord>>(
        DatabaseFailure(message: 'Failed to load weakness tracker.', cause: e),
      );
    }
  }

  @override
  Future<Result<void>> resolveWeakness(int weaknessId) async {
    try {
      final db = await _appDatabase.database;
      await db.delete(
        DatabaseSchema.weaknessesTable,
        where: 'id = ?',
        whereArgs: <Object?>[weaknessId],
      );
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        DatabaseFailure(message: 'Failed to resolve weakness.', cause: e),
      );
    }
  }

  @override
  Future<Result<LeitnerImportResult>> importSuggestedVocabToLeitner(
    List<SuggestedVocab> vocabItems, {
    required DateTime today,
  }) async {
    if (vocabItems.isEmpty) {
      return const Success<LeitnerImportResult>(
        LeitnerImportResult(addedCount: 0, skippedCount: 0),
      );
    }
    try {
      final db = await _appDatabase.database;
      final todayIso = AppDateUtils.formatIsoDate(today);
      final createdAt = today.toUtc().toIso8601String();

      final result = await db.transaction<LeitnerImportResult>((txn) async {
        var added = 0;
        var skipped = 0;

        for (final item in vocabItems) {
          final word = item.word.trim();
          final meaning = item.persianMeaning.trim();
          if (word.isEmpty || meaning.isEmpty) {
            skipped++;
            continue;
          }
          final article = GermanArticle.tryParse(item.article)?.label;
          final id = await txn.insert(
            DatabaseSchema.leitnerCardsTable,
            <String, Object?>{
              'word': word,
              'article': article,
              'plural': _clean(item.plural),
              'verb_forms': _clean(item.verbForms),
              'persian_meaning': meaning,
              'example_de': _clean(item.exampleDe),
              'example_fa': _clean(item.exampleFa),
              'lektion_id': null,
              'box': 1,
              'next_review_date': todayIso,
              'created_at': createdAt,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (id > 0) {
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
          message: 'Failed to import vocabulary to Leitner Box 1.',
          cause: e,
        ),
      );
    }
  }

  WeeklyExamRecord _mapExam(Map<String, Object?> row) {
    return WeeklyExamRecord(
      id: row['id'] as int?,
      date: row['date'] as String? ?? '',
      upToLektion: row['up_to_lektion'] as int? ?? 1,
      lesenScore: row['lesen_score'] as int? ?? 0,
      hoerenScore: row['hoeren_score'] as int? ?? 0,
      schreibenScore: row['schreiben_score'] as int? ?? 0,
      sprechenScore: row['sprechen_score'] as int? ?? 0,
      detailsJson: row['details_json'] as String? ?? '{}',
    );
  }

  static String? _clean(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
