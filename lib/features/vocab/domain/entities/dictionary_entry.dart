/// Origin of a dictionary entry inside `dictionary_entries`.
enum DictionarySource {
  starter('starter', 'Offline'),
  imported('imported', 'Imported'),
  aiCache('ai_cache', 'AI');

  const DictionarySource(this.storageKey, this.badgeLabel);

  /// Persisted value stored in SQLite (`starter` | `imported` | `ai_cache`).
  final String storageKey;

  /// Compact badge label shown in search results.
  final String badgeLabel;

  static DictionarySource fromStorageKey(String? raw) {
    return DictionarySource.values.firstWhere(
      (source) => source.storageKey == raw,
      orElse: () => DictionarySource.starter,
    );
  }
}

/// Immutable German-Persian dictionary entry indexed by SQLite FTS5.
class DictionaryEntry {
  const DictionaryEntry({
    required this.word,
    required this.persianMeaning,
    required this.source,
    required this.updatedAt,
    this.id,
    this.article,
    this.plural,
    this.verbForms,
    this.exampleDe,
    this.exampleFa,
  });

  final int? id;
  final String word;
  final String? article;
  final String? plural;
  final String? verbForms;
  final String persianMeaning;
  final String? exampleDe;
  final String? exampleFa;
  final DictionarySource source;
  final DateTime updatedAt;

  /// Formatted German headword including definite article when present.
  String get displayGerman =>
      article == null || article!.isEmpty ? word : '$article $word';
}

/// Summary returned after importing entries from an external SQLite dictionary.
class DictionaryImportResult {
  const DictionaryImportResult({
    required this.addedCount,
    required this.skippedCount,
  });

  final int addedCount;
  final int skippedCount;
}
