import '../../../../core/error/result.dart';
import '../entities/leitner_card.dart';

/// Repository contract for offline 5-box Leitner flashcards and SRS reviews.
abstract interface class LeitnerRepository {
  /// Returns total and due counts for each of Boxes 1–5 as of [todayIso].
  Future<Result<List<LeitnerBoxSummary>>> getBoxSummaries(String todayIso);

  /// Returns flashcards optionally filtered by [bookId], [lektionId], or [box].
  Future<Result<List<LeitnerCard>>> getCards({
    int? bookId,
    int? lektionId,
    int? box,
  });

  /// Returns all due flashcards as of [todayIso], optionally scoped to [box].
  Future<Result<List<LeitnerCard>>> getDueCards({
    required String todayIso,
    int? box,
  });

  /// Inserts a new custom flashcard (duplicate-safe). Returns its ID.
  Future<Result<int>> addCard(LeitnerCard card);

  /// Updates an existing flashcard's fields.
  Future<Result<void>> updateCard(LeitnerCard card);

  /// Deletes a flashcard by [cardId].
  Future<Result<void>> deleteCard(int cardId);

  /// Applies a Leitner review (`known` right swipe / `again` left swipe).
  Future<Result<LeitnerCard>> applyReview({
    required LeitnerCard card,
    required bool known,
    required DateTime today,
  });

  /// Imports all vocabulary of [lektionId] into Box 1 (duplicate-safe).
  Future<Result<LeitnerImportResult>> importLektionVocab({
    required int lektionId,
    required DateTime today,
  });
}
