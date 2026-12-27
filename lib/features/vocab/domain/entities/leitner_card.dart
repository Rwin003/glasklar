/// Immutable flashcard entity managed by the offline 5-box Leitner SRS engine.
class LeitnerCard {
  const LeitnerCard({
    required this.word,
    required this.persianMeaning,
    required this.box,
    required this.nextReviewDate,
    required this.createdAt,
    this.id,
    this.article,
    this.plural,
    this.verbForms,
    this.exampleDe,
    this.exampleFa,
    this.lektionId,
    this.lektionNumber,
    this.bookId,
    this.bookTitle,
  });

  final int? id;
  final String word;
  final String? article;
  final String? plural;
  final String? verbForms;
  final String persianMeaning;
  final String? exampleDe;
  final String? exampleFa;
  final int? lektionId;
  final int box;

  /// Scheduled calendar review date in ISO-8601 `YYYY-MM-DD` format.
  final String nextReviewDate;

  /// Creation timestamp in UTC ISO-8601 format.
  final DateTime createdAt;

  // Optional joined metadata for filtering and card badges.
  final int? lektionNumber;
  final int? bookId;
  final String? bookTitle;

  /// Formatted German headword including article when present.
  String get displayGerman =>
      article == null || article!.isEmpty ? word : '$article $word';

  LeitnerCard copyWith({
    int? id,
    String? word,
    String? article,
    bool clearArticle = false,
    String? plural,
    bool clearPlural = false,
    String? verbForms,
    bool clearVerbForms = false,
    String? persianMeaning,
    String? exampleDe,
    bool clearExampleDe = false,
    String? exampleFa,
    bool clearExampleFa = false,
    int? lektionId,
    int? box,
    String? nextReviewDate,
    DateTime? createdAt,
    int? lektionNumber,
    int? bookId,
    String? bookTitle,
  }) {
    return LeitnerCard(
      id: id ?? this.id,
      word: word ?? this.word,
      article: clearArticle ? null : (article ?? this.article),
      plural: clearPlural ? null : (plural ?? this.plural),
      verbForms: clearVerbForms ? null : (verbForms ?? this.verbForms),
      persianMeaning: persianMeaning ?? this.persianMeaning,
      exampleDe: clearExampleDe ? null : (exampleDe ?? this.exampleDe),
      exampleFa: clearExampleFa ? null : (exampleFa ?? this.exampleFa),
      lektionId: lektionId ?? this.lektionId,
      box: box ?? this.box,
      nextReviewDate: nextReviewDate ?? this.nextReviewDate,
      createdAt: createdAt ?? this.createdAt,
      lektionNumber: lektionNumber ?? this.lektionNumber,
      bookId: bookId ?? this.bookId,
      bookTitle: bookTitle ?? this.bookTitle,
    );
  }
}

/// Summary statistics for a single Leitner box (`1..5`).
class LeitnerBoxSummary {
  const LeitnerBoxSummary({
    required this.box,
    required this.intervalDays,
    required this.totalCount,
    required this.dueCount,
  });

  final int box;
  final int intervalDays;
  final int totalCount;
  final int dueCount;
}

/// Outcome of a duplicate-safe bulk vocabulary import into Leitner Box 1.
class LeitnerImportResult {
  const LeitnerImportResult({
    required this.addedCount,
    required this.skippedCount,
  });

  final int addedCount;
  final int skippedCount;

  int get totalProcessed => addedCount + skippedCount;
}
