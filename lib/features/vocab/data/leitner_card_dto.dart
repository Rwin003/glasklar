import '../domain/entities/leitner_card.dart';

/// SQLite serialization helpers for [LeitnerCard].
abstract final class LeitnerCardDto {
  static Map<String, Object?> toMap(LeitnerCard card) {
    return <String, Object?>{
      if (card.id != null) 'id': card.id,
      'word': card.word.trim(),
      'article': _normalizeNullable(card.article),
      'plural': _normalizeNullable(card.plural),
      'verb_forms': _normalizeNullable(card.verbForms),
      'persian_meaning': card.persianMeaning.trim(),
      'example_de': _normalizeNullable(card.exampleDe),
      'example_fa': _normalizeNullable(card.exampleFa),
      'lektion_id': card.lektionId,
      'box': card.box,
      'next_review_date': card.nextReviewDate,
      'created_at': card.createdAt.toUtc().toIso8601String(),
    };
  }

  static LeitnerCard fromMap(Map<String, Object?> map) {
    return LeitnerCard(
      id: map['id'] as int?,
      word: map['word'] as String? ?? '',
      article: map['article'] as String?,
      plural: map['plural'] as String?,
      verbForms: map['verb_forms'] as String?,
      persianMeaning: map['persian_meaning'] as String? ?? '',
      exampleDe: map['example_de'] as String?,
      exampleFa: map['example_fa'] as String?,
      lektionId: map['lektion_id'] as int?,
      box: map['box'] as int? ?? 1,
      nextReviewDate: map['next_review_date'] as String? ?? '',
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      lektionNumber: map['lektion_number'] as int?,
      bookId: map['book_id'] as int?,
      bookTitle: map['book_title'] as String?,
    );
  }

  static String? _normalizeNullable(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
