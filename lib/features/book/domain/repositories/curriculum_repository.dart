import '../../../../core/error/result.dart';
import '../entities/book_entities.dart';
import '../entities/curriculum_book_pack.dart';
import '../entities/pdf_lektion_import.dart';

/// Repository contract for multi-book curriculum data and custom book imports.
abstract interface class CurriculumRepository {
  /// Returns all installed textbooks ordered by `sort_order ASC, id ASC`.
  Future<Result<List<Book>>> getBooks();

  /// Marks [bookId] as active and returns the first Lektion number of that book.
  Future<Result<int>> setActiveBook(int bookId);

  /// Returns all Lektions belonging to [bookId] ordered by `number ASC`.
  Future<Result<List<Lektion>>> getLektionsForBook(int bookId);

  /// Returns a single Lektion by [lektionId].
  Future<Result<Lektion?>> getLektionById(int lektionId);

  /// Finds a Lektion inside [bookId] matching chapter [number], if present.
  Future<Result<Lektion?>> findLektionByNumber({
    required int bookId,
    required int number,
  });

  /// Saves an AI-extracted Lektion into `lektions`, `book_vocab`,
  /// `dictionary_entries` (`source = 'imported'`), and optionally Leitner Box 1.
  Future<Result<PdfLektionSaveSummary>> saveExtractedLektion({
    required int bookId,
    required LektionPackEntry lektion,
    required LektionConflictStrategy conflictStrategy,
    required bool addToLeitner,
    required DateTime today,
  });

  /// Toggles the `is_completed` flag for [lektionId].
  Future<Result<void>> setLektionCompleted({
    required int lektionId,
    required bool isCompleted,
  });

  /// Returns all vocabulary items belonging to [lektionId].
  Future<Result<List<BookVocabItem>>> getVocabForLektion(int lektionId);

  /// Imports or updates a validated [CurriculumBookPack] and activates it.
  Future<Result<int>> importBookPack(
    CurriculumBookPack pack, {
    bool setActive = true,
  });

  /// Creates a new custom textbook in-app and returns its generated ID.
  Future<Result<int>> createCustomBook({
    required String title,
    required String cefrLevel,
    bool setActive = true,
  });

  /// Adds a custom Lektion to [bookId] and returns its generated ID.
  Future<Result<int>> addCustomLektion({
    required int bookId,
    required int number,
    required String title,
    required List<String> grammarTopics,
    required String roleplayScenario,
  });

  /// Updates the title and CEFR level of an existing textbook.
  Future<Result<void>> updateBook({
    required int bookId,
    required String title,
    required String cefrLevel,
  });

  /// Deletes a textbook (and records its `book_key` so bundled books are not
  /// re-seeded on the next launch). Returns the new active book ID, or `null`
  /// if no books remain.
  Future<Result<int?>> deleteBook(int bookId);

  /// Deletes an individual Lektion (cascading `book_vocab`, preserving
  /// Leitner flashcards with `lektion_id = NULL`).
  Future<Result<void>> deleteLektion(int lektionId);

  /// Builds the curriculum prompt context up to [currentLektionNumber].
  Future<Result<StudyCurriculumContext>> getStudyCurriculumContext(
    int currentLektionNumber,
  );
}
