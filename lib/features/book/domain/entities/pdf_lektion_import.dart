import 'curriculum_book_pack.dart';

/// Lifecycle stage of the 2-step AI PDF Lektion importer flow.
enum PdfExtractionStage { idle, uploading, analyzing, ready, saving }

/// Resolution strategy when saving an extracted Lektion whose number already exists.
enum LektionConflictStrategy { merge, overwrite }

/// Single extracted vocabulary row awaiting learner review/filtering before saving.
class ExtractedVocabCandidate {
  const ExtractedVocabCandidate({
    required this.word,
    required this.persianMeaning,
    this.article,
    this.plural,
    this.verbForms,
    this.exampleDe,
    this.exampleFa,
    this.isSelected = true,
  });

  final String word;
  final String? article;
  final String? plural;
  final String? verbForms;
  final String persianMeaning;
  final String? exampleDe;
  final String? exampleFa;
  final bool isSelected;

  ExtractedVocabCandidate copyWith({bool? isSelected}) {
    return ExtractedVocabCandidate(
      word: word,
      article: article,
      plural: plural,
      verbForms: verbForms,
      persianMeaning: persianMeaning,
      exampleDe: exampleDe,
      exampleFa: exampleFa,
      isSelected: isSelected ?? this.isSelected,
    );
  }

  /// Converts this candidate into the canonical [VocabPackEntry] schema.
  VocabPackEntry toVocabPackEntry() => VocabPackEntry(
    word: word,
    article: article,
    plural: plural,
    verbForms: verbForms,
    persianMeaning: persianMeaning,
    exampleDe: exampleDe,
    exampleFa: exampleFa,
  );
}

/// Editable Lektion draft produced by Gemini from a textbook PDF.
class ExtractedLektionDraft {
  const ExtractedLektionDraft({
    required this.number,
    required this.title,
    required this.grammarTopics,
    required this.roleplayScenario,
    required this.vocabulary,
  });

  final int number;
  final String title;
  final List<String> grammarTopics;
  final String roleplayScenario;
  final List<ExtractedVocabCandidate> vocabulary;

  int get selectedVocabCount =>
      vocabulary.where((item) => item.isSelected).length;

  ExtractedLektionDraft copyWith({
    int? number,
    String? title,
    List<String>? grammarTopics,
    String? roleplayScenario,
    List<ExtractedVocabCandidate>? vocabulary,
  }) {
    return ExtractedLektionDraft(
      number: number ?? this.number,
      title: title ?? this.title,
      grammarTopics: grammarTopics ?? this.grammarTopics,
      roleplayScenario: roleplayScenario ?? this.roleplayScenario,
      vocabulary: vocabulary ?? this.vocabulary,
    );
  }

  /// Produces a [LektionPackEntry] containing only checked vocabulary items.
  LektionPackEntry toLektionPackEntry() => LektionPackEntry(
    number: number,
    title: title.trim(),
    grammarTopics: grammarTopics
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList(),
    roleplayScenario: roleplayScenario.trim(),
    vocabulary: vocabulary
        .where((item) => item.isSelected)
        .map((item) => item.toVocabPackEntry())
        .toList(),
  );
}

/// Summary returned after committing an extracted PDF Lektion to SQLite.
class PdfLektionSaveSummary {
  const PdfLektionSaveSummary({
    required this.bookId,
    required this.lektionId,
    required this.lektionNumber,
    required this.savedVocabCount,
    required this.dictionaryAddedCount,
    required this.leitnerAddedCount,
    required this.leitnerSkippedCount,
    this.skippedVocabCount = 0,
  });

  final int bookId;
  final int lektionId;
  final int lektionNumber;
  final int savedVocabCount;
  final int skippedVocabCount;
  final int dictionaryAddedCount;
  final int leitnerAddedCount;
  final int leitnerSkippedCount;

  /// Human-readable snackbar message summarizing all DB updates.
  String toSummaryMessage() {
    final newLabel = savedVocabCount == 1 ? 'word' : 'words';
    final dupLabel = skippedVocabCount == 1 ? 'duplicate' : 'duplicates';
    final buffer = StringBuffer(
      'Saved: +$savedVocabCount new $newLabel ($skippedVocabCount $dupLabel skipped)',
    );
    if (leitnerAddedCount > 0) {
      buffer.write(' · +$leitnerAddedCount to Leitner Box 1');
    }
    return buffer.toString();
  }
}
