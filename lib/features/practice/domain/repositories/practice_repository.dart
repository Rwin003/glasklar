import '../../../../core/error/result.dart';
import '../../../vocab/domain/entities/leitner_card.dart';
import '../entities/roleplay_models.dart';
import '../entities/weekly_exam_models.dart';

/// Repository contract for persisted Weekly Exams, Weaknesses, and vocab import.
abstract interface class PracticeRepository {
  /// Inserts a completed [WeeklyExamRecord] and returns its generated row ID.
  Future<Result<int>> insertExam(WeeklyExamRecord exam);

  /// Returns the most recent [limit] exams ordered newest first.
  Future<Result<List<WeeklyExamRecord>>> getRecentExams({int limit = 10});

  /// Returns all completed exams ordered chronologically (oldest first).
  Future<Result<List<WeeklyExamRecord>>> getAllExams();

  /// Atomically upserts detected weaknesses, incrementing `occurrence_count`.
  Future<Result<void>> upsertWeaknesses(
    List<DetectedWeakness> weaknesses, {
    required DateTime today,
  });

  /// Returns all tracked weaknesses ranked by `occurrence_count DESC`.
  Future<Result<List<WeaknessRecord>>> getRankedWeaknesses();

  /// Marks a weakness resolved by removing it from SQLite.
  Future<Result<void>> resolveWeakness(int weaknessId);

  /// Duplicate-safely imports [vocabItems] into Leitner Box 1.
  Future<Result<LeitnerImportResult>> importSuggestedVocabToLeitner(
    List<SuggestedVocab> vocabItems, {
    required DateTime today,
  });
}
