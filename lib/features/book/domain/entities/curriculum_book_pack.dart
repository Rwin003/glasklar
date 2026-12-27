import 'dart:convert';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/utils/german_article_helper.dart';

/// Current supported version of the `CurriculumBookPack` JSON contract.
const int kCurriculumPackSchemaVersion = 1;

/// Immutable vocabulary item inside a [LektionPackEntry].
class VocabPackEntry {
  const VocabPackEntry({
    required this.word,
    required this.persianMeaning,
    this.article,
    this.plural,
    this.verbForms,
    this.exampleDe,
    this.exampleFa,
  });

  final String word;
  final String? article;
  final String? plural;
  final String? verbForms;
  final String persianMeaning;
  final String? exampleDe;
  final String? exampleFa;
}

/// Immutable Lektion definition inside a [CurriculumBookPack].
class LektionPackEntry {
  const LektionPackEntry({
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
  final List<VocabPackEntry> vocabulary;
}

/// Versioned, strictly validated data-driven textbook pack loaded from JSON.
///
/// Bundled textbooks (`assets/curriculum/*.json`) and user-imported `.json`
/// packs share this exact schema so new levels (e.g., B1.1, B1.2, B2) can be
/// added without modifying Dart source code.
class CurriculumBookPack {
  const CurriculumBookPack({
    required this.schemaVersion,
    required this.bookKey,
    required this.title,
    required this.cefrLevel,
    required this.sortOrder,
    required this.lektions,
  });

  final int schemaVersion;
  final String bookKey;
  final String title;
  final String cefrLevel;
  final int sortOrder;
  final List<LektionPackEntry> lektions;

  /// Parses and validates a raw JSON string into a [CurriculumBookPack].
  static Result<CurriculumBookPack> parseJsonString(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (e) {
      return Err<CurriculumBookPack>(
        ValidationFailure(message: 'Invalid JSON syntax: ${e.message}'),
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return const Err<CurriculumBookPack>(
        ValidationFailure(message: 'Book pack root must be a JSON object.'),
      );
    }
    return fromJson(decoded);
  }

  /// Validates and deserializes a decoded JSON [map] into a [CurriculumBookPack].
  static Result<CurriculumBookPack> fromJson(Map<String, dynamic> map) {
    final schemaVersion = map['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion != kCurriculumPackSchemaVersion) {
      return Err<CurriculumBookPack>(
        ValidationFailure(
          message:
              'Unsupported schemaVersion "$schemaVersion". Expected $kCurriculumPackSchemaVersion.',
        ),
      );
    }

    final bookKey = _readNonEmptyString(map['bookKey']);
    if (bookKey == null) {
      return const Err<CurriculumBookPack>(
        ValidationFailure(message: 'Missing or empty "bookKey".'),
      );
    }

    final title = _readNonEmptyString(map['title']);
    if (title == null) {
      return const Err<CurriculumBookPack>(
        ValidationFailure(message: 'Missing or empty "title".'),
      );
    }

    final cefrLevel = _readNonEmptyString(map['cefrLevel']);
    if (cefrLevel == null) {
      return const Err<CurriculumBookPack>(
        ValidationFailure(message: 'Missing or empty "cefrLevel".'),
      );
    }

    final rawSortOrder = map['sortOrder'];
    final sortOrder = rawSortOrder is int ? rawSortOrder : 100;

    final rawLektions = map['lektions'];
    if (rawLektions is! List || rawLektions.isEmpty) {
      return const Err<CurriculumBookPack>(
        ValidationFailure(
          message: '"lektions" must be a non-empty JSON array.',
        ),
      );
    }

    final seenNumbers = <int>{};
    final lektions = <LektionPackEntry>[];

    for (var i = 0; i < rawLektions.length; i++) {
      final item = rawLektions[i];
      if (item is! Map<String, dynamic>) {
        return Err<CurriculumBookPack>(
          ValidationFailure(message: 'Lektion at index $i must be an object.'),
        );
      }

      final number = item['number'];
      if (number is! int || number <= 0) {
        return Err<CurriculumBookPack>(
          ValidationFailure(
            message: 'Lektion at index $i has invalid positive "number".',
          ),
        );
      }
      if (!seenNumbers.add(number)) {
        return Err<CurriculumBookPack>(
          ValidationFailure(message: 'Duplicate Lektion number $number.'),
        );
      }

      final lektionTitle = _readNonEmptyString(item['title']);
      if (lektionTitle == null) {
        return Err<CurriculumBookPack>(
          ValidationFailure(message: 'Lektion $number is missing "title".'),
        );
      }

      final rawGrammar = item['grammarTopics'];
      if (rawGrammar is! List) {
        return Err<CurriculumBookPack>(
          ValidationFailure(
            message: 'Lektion $number must define "grammarTopics" as a list.',
          ),
        );
      }
      final grammarTopics = <String>[];
      for (final topic in rawGrammar) {
        final cleaned = _readNonEmptyString(topic);
        if (cleaned == null) {
          return Err<CurriculumBookPack>(
            ValidationFailure(
              message: 'Lektion $number has an empty grammar topic.',
            ),
          );
        }
        grammarTopics.add(cleaned);
      }

      final roleplayScenario =
          _readNullableString(item['roleplayScenario']) ?? '';

      final rawVocab = item['vocabulary'];
      if (rawVocab is! List) {
        return Err<CurriculumBookPack>(
          ValidationFailure(
            message: 'Lektion $number must define "vocabulary" as a list.',
          ),
        );
      }
      final vocabItems = <VocabPackEntry>[];
      for (var v = 0; v < rawVocab.length; v++) {
        final vItem = rawVocab[v];
        if (vItem is! Map<String, dynamic>) {
          return Err<CurriculumBookPack>(
            ValidationFailure(
              message: 'Lektion $number vocabulary[$v] must be an object.',
            ),
          );
        }

        final word = _readNonEmptyString(vItem['word']);
        if (word == null) {
          return Err<CurriculumBookPack>(
            ValidationFailure(
              message: 'Lektion $number vocabulary[$v] is missing "word".',
            ),
          );
        }

        final persianMeaning = _readNonEmptyString(vItem['persianMeaning']);
        if (persianMeaning == null) {
          return Err<CurriculumBookPack>(
            ValidationFailure(
              message:
                  'Lektion $number vocabulary "$word" is missing "persianMeaning".',
            ),
          );
        }

        final rawArticle = _readNullableString(vItem['article']);
        String? normalizedArticle;
        if (rawArticle != null) {
          final parsedArticle = GermanArticle.tryParse(rawArticle);
          if (parsedArticle == null) {
            return Err<CurriculumBookPack>(
              ValidationFailure(
                message:
                    'Lektion $number vocabulary "$word" has invalid article "$rawArticle". Expected der, die, das, or null.',
              ),
            );
          }
          normalizedArticle = parsedArticle.label;
        }

        vocabItems.add(
          VocabPackEntry(
            word: word,
            article: normalizedArticle,
            plural: _readNullableString(vItem['plural']),
            verbForms: _readNullableString(vItem['verbForms']),
            persianMeaning: persianMeaning,
            exampleDe: _readNullableString(vItem['exampleDe']),
            exampleFa: _readNullableString(vItem['exampleFa']),
          ),
        );
      }

      lektions.add(
        LektionPackEntry(
          number: number,
          title: lektionTitle,
          grammarTopics: grammarTopics,
          roleplayScenario: roleplayScenario,
          vocabulary: vocabItems,
        ),
      );
    }

    lektions.sort((a, b) => a.number.compareTo(b.number));

    return Success<CurriculumBookPack>(
      CurriculumBookPack(
        schemaVersion: schemaVersion,
        bookKey: bookKey,
        title: title,
        cefrLevel: cefrLevel,
        sortOrder: sortOrder,
        lektions: lektions,
      ),
    );
  }

  static String? _readNonEmptyString(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _readNullableString(Object? value) {
    if (value == null) {
      return null;
    }
    return _readNonEmptyString(value);
  }
}
