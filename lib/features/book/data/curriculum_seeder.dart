import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/database_schema.dart';
import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../domain/entities/curriculum_book_pack.dart';

/// Function signature for loading raw JSON strings of bundled curriculum packs.
typedef CurriculumPackLoader = Future<List<String>> Function();

/// Idempotent seeder that loads versioned JSON book packs into SQLite.
abstract final class CurriculumSeeder {
  /// Default loader reading bundled curriculum packs from Flutter assets.
  static Future<List<String>> loadBundledAssetPacks() async {
    final payloads = <String>[];
    for (final assetPath in AppConstants.bundledCurriculumAssets) {
      payloads.add(await rootBundle.loadString(assetPath));
    }
    return payloads;
  }

  /// Seeds all JSON [rawJsonPacks] idempotently, preserving user progress flags
  /// and respecting any bundled books explicitly deleted by the user.
  static Future<Result<int>> seedRawJsonPacks(
    Database db,
    List<String> rawJsonPacks,
  ) async {
    final dismissedKeys = await _loadDismissedBookKeys(db);
    var seededBooks = 0;
    for (final raw in rawJsonPacks) {
      final parsed = CurriculumBookPack.parseJsonString(raw);
      final pack = parsed.valueOrNull;
      if (pack == null) {
        return Err<int>(
          parsed.failureOrNull ??
              const ValidationFailure(message: 'Failed to parse book pack.'),
        );
      }
      if (dismissedKeys.contains(pack.bookKey)) {
        continue;
      }
      final result = await upsertBookPack(db, pack, activateIfFirst: true);
      if (!result.isSuccess) {
        return Err<int>(result.failureOrNull!);
      }
      seededBooks++;
    }
    return Success<int>(seededBooks);
  }

  static Future<Set<String>> _loadDismissedBookKeys(Database db) async {
    try {
      final rows = await db.query(
        DatabaseSchema.dismissedBundledBooksTable,
        columns: const <String>['book_key'],
      );
      return rows
          .map((row) => (row['book_key'] as String? ?? '').trim())
          .where((key) => key.isNotEmpty)
          .toSet();
    } catch (_) {
      return const <String>{};
    }
  }

  /// Inserts or updates [pack] inside [db] without duplicating books, Lektions,
  /// or vocabulary rows, and without resetting `is_active` or `is_completed`.
  static Future<Result<int>> upsertBookPack(
    Database db,
    CurriculumBookPack pack, {
    bool activateIfFirst = false,
  }) async {
    try {
      final bookId = await db.transaction<int>((txn) async {
        final existingBooks = await txn.query(
          DatabaseSchema.booksTable,
          where: 'book_key = ? OR (book_key IS NULL AND title = ?)',
          whereArgs: <Object?>[pack.bookKey, pack.title],
          limit: 1,
        );

        final int resolvedBookId;
        if (existingBooks.isNotEmpty) {
          resolvedBookId = existingBooks.first['id'] as int;
          await txn.update(
            DatabaseSchema.booksTable,
            <String, Object?>{
              'book_key': pack.bookKey,
              'title': pack.title,
              'level': pack.cefrLevel,
              'sort_order': pack.sortOrder,
            },
            where: 'id = ?',
            whereArgs: <Object?>[resolvedBookId],
          );
        } else {
          final activeCount =
              Sqflite.firstIntValue(
                await txn.rawQuery(
                  'SELECT COUNT(*) FROM ${DatabaseSchema.booksTable} WHERE is_active = 1',
                ),
              ) ??
              0;
          final shouldActivate = activateIfFirst && activeCount == 0;
          resolvedBookId = await txn.insert(
            DatabaseSchema.booksTable,
            <String, Object?>{
              'book_key': pack.bookKey,
              'title': pack.title,
              'level': pack.cefrLevel,
              'sort_order': pack.sortOrder,
              'is_active': shouldActivate ? 1 : 0,
            },
          );
        }

        for (final lektion in pack.lektions) {
          final existingLektions = await txn.query(
            DatabaseSchema.lektionsTable,
            columns: const <String>['id'],
            where: 'book_id = ? AND number = ?',
            whereArgs: <Object?>[resolvedBookId, lektion.number],
            limit: 1,
          );

          final int lektionId;
          if (existingLektions.isNotEmpty) {
            lektionId = existingLektions.first['id'] as int;
            await txn.update(
              DatabaseSchema.lektionsTable,
              <String, Object?>{
                'title': lektion.title,
                'grammar_topics_json': jsonEncode(lektion.grammarTopics),
                'roleplay_scenario': lektion.roleplayScenario,
              },
              where: 'id = ?',
              whereArgs: <Object?>[lektionId],
            );
          } else {
            lektionId = await txn.insert(
              DatabaseSchema.lektionsTable,
              <String, Object?>{
                'book_id': resolvedBookId,
                'number': lektion.number,
                'title': lektion.title,
                'grammar_topics_json': jsonEncode(lektion.grammarTopics),
                'roleplay_scenario': lektion.roleplayScenario,
                'is_completed': 0,
              },
            );
          }

          for (final vocab in lektion.vocabulary) {
            await txn.insert(DatabaseSchema.bookVocabTable, <String, Object?>{
              'lektion_id': lektionId,
              'word': vocab.word,
              'article': vocab.article,
              'plural': vocab.plural,
              'verb_forms': vocab.verbForms,
              'persian_meaning': vocab.persianMeaning,
              'example_de': vocab.exampleDe,
              'example_fa': vocab.exampleFa,
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }

        return resolvedBookId;
      });

      return Success<int>(bookId);
    } catch (e) {
      return Err<int>(
        DatabaseFailure(
          message: 'Failed to seed curriculum pack "${pack.title}".',
          cause: e,
        ),
      );
    }
  }
}
