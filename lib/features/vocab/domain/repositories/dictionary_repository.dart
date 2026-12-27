import '../../../../core/error/result.dart';
import '../entities/dictionary_entry.dart';

/// Repository contract for the hybrid offline FTS5 + Gemini cached dictionary.
abstract interface class DictionaryRepository {
  /// Searches the local SQLite FTS5 index for German or Persian [query].
  Future<Result<List<DictionaryEntry>>> searchOffline(
    String query, {
    int limit = 40,
  });

  /// Queries Gemini for structured dictionary metadata and caches it locally.
  Future<Result<DictionaryEntry>> lookupWithAiAndCache(String query);

  /// Inserts or updates [entry] in `dictionary_entries` (synced to FTS5).
  Future<Result<int>> upsertEntry(DictionaryEntry entry);

  /// Returns the total number of unique entries stored in the local dictionary.
  Future<Result<int>> getEntryCount();

  /// Inserts [entry] into Leitner Box 1 (duplicate-safe). Returns card ID.
  Future<Result<int>> addEntryToLeitner(
    DictionaryEntry entry, {
    required DateTime today,
  });

  /// Imports entries from an external `.db`/`.sqlite` dictionary file.
  Future<Result<DictionaryImportResult>> importExternalSqliteDb(
    String filePath,
  );
}
