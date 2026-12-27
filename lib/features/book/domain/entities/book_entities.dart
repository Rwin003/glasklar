/// Immutable textbook entity stored in SQLite (`books` table).
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.cefrLevel,
    required this.sortOrder,
    required this.isActive,
    required this.completedCount,
    required this.totalCount,
    this.bookKey,
  });

  final int id;
  final String? bookKey;
  final String title;
  final String cefrLevel;
  final int sortOrder;
  final bool isActive;
  final int completedCount;
  final int totalCount;

  /// Completion fraction from `0.0` to `1.0`.
  double get progress =>
      totalCount > 0 ? (completedCount / totalCount).clamp(0.0, 1.0) : 0.0;

  /// Whether every Lektion in this book is marked complete.
  bool get isFullyCompleted => totalCount > 0 && completedCount >= totalCount;
}

/// Immutable chapter/unit entity inside a [Book] (`lektions` table).
class Lektion {
  const Lektion({
    required this.id,
    required this.bookId,
    required this.number,
    required this.title,
    required this.grammarTopics,
    required this.roleplayScenario,
    required this.isCompleted,
    this.vocabCount = 0,
  });

  final int id;
  final int bookId;
  final int number;
  final String title;
  final List<String> grammarTopics;
  final String roleplayScenario;
  final bool isCompleted;
  final int vocabCount;
}

/// Vocabulary entry belonging to a [Lektion] (`book_vocab` table).
class BookVocabItem {
  const BookVocabItem({
    required this.id,
    required this.lektionId,
    required this.word,
    required this.persianMeaning,
    this.article,
    this.plural,
    this.verbForms,
    this.exampleDe,
    this.exampleFa,
  });

  final int id;
  final int lektionId;
  final String word;
  final String? article;
  final String? plural;
  final String? verbForms;
  final String persianMeaning;
  final String? exampleDe;
  final String? exampleFa;

  /// Formatted German headword including article when present (e.g. `die Eigenschaft`).
  String get displayGerman =>
      article == null || article!.isEmpty ? word : '$article $word';
}

/// Curriculum context snapshot injected into AI Roleplay and Weekly Exam prompts.
class StudyCurriculumContext {
  const StudyCurriculumContext({
    required this.activeBookTitle,
    required this.cefrLevel,
    required this.currentLektionNumber,
    required this.grammarTopics,
    required this.keyVocabulary,
    required this.masteredPriorBooks,
  });

  final String activeBookTitle;
  final String cefrLevel;
  final int currentLektionNumber;

  /// Grammar rules accumulated from the first Lektion up to [currentLektionNumber].
  final List<String> grammarTopics;

  /// Key German vocabulary words from the first Lektion up to [currentLektionNumber].
  final List<String> keyVocabulary;

  /// Titles and CEFR levels of prior completed books treated as mastered background.
  final List<String> masteredPriorBooks;

  /// Formats a concise German/English prompt block for Gemini system instructions.
  String toPromptSummary() {
    final buffer = StringBuffer()
      ..writeln('Active textbook: $activeBookTitle (CEFR $cefrLevel)')
      ..writeln('Current Lektion: $currentLektionNumber');
    if (masteredPriorBooks.isNotEmpty) {
      buffer.writeln('Mastered prior books: ${masteredPriorBooks.join(', ')}');
    }
    if (grammarTopics.isNotEmpty) {
      buffer.writeln('Grammar topics covered: ${grammarTopics.join('; ')}');
    }
    if (keyVocabulary.isNotEmpty) {
      buffer.writeln('Key vocabulary: ${keyVocabulary.take(40).join(', ')}');
    }
    return buffer.toString().trim();
  }
}
