import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/utils/german_article_helper.dart';
import '../../../core/utils/german_text_normalizer.dart';

/// Loader signature supplying the raw JSON string for starter dictionary entries.
typedef StarterDictionaryLoader = Future<String> Function();

/// Idempotent seeder populating `dictionary_entries` (and optional FTS5 via triggers).
abstract final class DictionarySeeder {
  /// Default loader reading the bundled starter A1/A2 JSON asset.
  static Future<String> loadBundledStarterDictionary() {
    return rootBundle.loadString(AppConstants.starterDictionaryAsset);
  }

  /// Mirrors bundled `book_vocab` words and inserts starter JSON words safely.
  ///
  /// Uses `INSERT OR IGNORE` so existing `ai_cache` or `imported` entries are
  /// never overwritten during app upgrades, and always populates `word_normalized`.
  static Future<void> seedStarterData(
    Database db, {
    required String starterJson,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      // 1. Copy all curriculum vocabulary into dictionary_entries as starter words.
      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO ${DatabaseSchema.dictionaryEntriesTable} (
          word, word_normalized, article, plural, verb_forms, persian_meaning,
          example_de, example_fa, source, updated_at
        )
        SELECT
          TRIM(word),
          ${DatabaseSchema.sqlNormalizeWordExpr('word')},
          NULLIF(TRIM(COALESCE(article, '')), ''),
          NULLIF(TRIM(COALESCE(plural, '')), ''),
          NULLIF(TRIM(COALESCE(verb_forms, '')), ''),
          TRIM(persian_meaning),
          NULLIF(TRIM(COALESCE(example_de, '')), ''),
          NULLIF(TRIM(COALESCE(example_fa, '')), ''),
          'starter',
          ?
        FROM ${DatabaseSchema.bookVocabTable}
        WHERE TRIM(COALESCE(word, '')) != ''
          AND TRIM(COALESCE(persian_meaning, '')) != ''
        ''',
        <Object?>[nowIso],
      );

      // 2. Seed high-frequency everyday A1/A2 starter entries from JSON asset.
      final decoded = jsonDecode(starterJson);
      if (decoded is List) {
        final batch = txn.batch();
        for (final item in decoded) {
          if (item is! Map<String, dynamic>) {
            continue;
          }
          final word = _clean(item['word']);
          final meaning = _clean(item['persianMeaning']);
          if (word == null || meaning == null) {
            continue;
          }
          final article = GermanArticle.tryParse(_clean(item['article']))
              ?.label;
          batch.insert(DatabaseSchema.dictionaryEntriesTable, <String, Object?>{
            'word': word,
            'word_normalized': GermanTextNormalizer.normalize(word),
            'article': article,
            'plural': _clean(item['plural']),
            'verb_forms': _clean(item['verbForms']),
            'persian_meaning': meaning,
            'example_de': _clean(item['exampleDe']),
            'example_fa': _clean(item['exampleFa']),
            'source': 'starter',
            'updated_at': nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        await batch.commit(noResult: true);
      }

      // 3. Backfill any legacy rows missing word_normalized.
      await txn.execute('''
        UPDATE ${DatabaseSchema.dictionaryEntriesTable}
        SET word_normalized = ${DatabaseSchema.sqlNormalizeWordExpr('word')}
        WHERE word_normalized = ''
      ''');
    });
  }

  static String? _clean(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
