import 'dart:convert';
import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/core/services/preferences_service.dart';
import 'package:deutschflow/features/settings/data/backup_service_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppDatabase appDatabase;
  late PreferencesService preferences;
  late BackupServiceImpl backupService;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'daily_goal_minutes': 45,
      'tts_speed': 0.7,
      'current_lektion_number': 4,
      'gemini_model': 'gemini-2.5-flash',
    });
    final prefs = await SharedPreferences.getInstance();
    preferences = PreferencesService(prefs);

    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => <String>[
        await File('assets/curriculum/menschen_a2_1.json').readAsString(),
      ],
      starterDictionaryLoader: () async =>
          File('assets/dictionary/starter_a1_a2.json').readAsString(),
    );
    backupService = BackupServiceImpl(
      appDatabase: appDatabase,
      preferences: preferences,
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'exports and restores full study progress without leaking secrets',
    () async {
      final db = await appDatabase.database;

      // Seed representative user data across tables.
      await db.insert(DatabaseSchema.leitnerCardsTable, <String, Object?>{
        'word': 'Gemütlichkeit',
        'article': 'die',
        'persian_meaning': 'آرامش و صمیمیت',
        'box': 3,
        'next_review_date': '2027-01-05',
        'created_at': DateTime.utc(2026, 12, 27).toIso8601String(),
      });
      await db.insert(DatabaseSchema.studySessionsTable, <String, Object?>{
        'date': '2026-12-27',
        'started_at': DateTime.utc(2026, 12, 27, 9).toIso8601String(),
        'duration_seconds': 1500,
        'category': 'speaking',
      });
      await db.insert(DatabaseSchema.weeklyExamsTable, <String, Object?>{
        'date': '2026-12-27',
        'up_to_lektion': 4,
        'lesen_score': 88,
        'hoeren_score': 76,
        'schreiben_score': 82,
        'sprechen_score': 79,
        'details_json': '{"note":"gut"}',
      });
      await db.insert(DatabaseSchema.weaknessesTable, <String, Object?>{
        'tag': 'wechselpraepositionen',
        'description_fa': 'تفکیک داتیو و آکوزاتیو با حروف اضافه دوحالته',
        'occurrence_count': 3,
        'last_seen': '2026-12-27',
      });
      await db.insert(DatabaseSchema.dictionaryEntriesTable, <String, Object?>{
        'word': 'Fernweh',
        'article': 'das',
        'persian_meaning': 'اشتیاق به سفر',
        'source': 'ai_cache',
        'updated_at': DateTime.utc(2026, 12, 27).toIso8601String(),
      });

      final exportResult = await backupService.exportBackupJson();
      expect(exportResult.isSuccess, isTrue);
      final rawJson = exportResult.valueOrNull!;
      expect(rawJson, isNot(contains('gemini_api_key')));
      expect(rawJson, isNot(contains('AIza')));

      // Wipe user tables and alter prefs before restoring.
      await db.delete(DatabaseSchema.leitnerCardsTable);
      await db.delete(DatabaseSchema.studySessionsTable);
      await db.delete(DatabaseSchema.weeklyExamsTable);
      await db.delete(DatabaseSchema.weaknessesTable);
      await db.delete(
        DatabaseSchema.dictionaryEntriesTable,
        where: 'source = ?',
        whereArgs: const <Object?>['ai_cache'],
      );
      await preferences.setDailyGoalMinutes(15);

      final restoreResult = await backupService.restoreBackupJson(rawJson);
      expect(restoreResult.isSuccess, isTrue);
      final summary = restoreResult.valueOrNull!;
      expect(summary.leitnerCardsCount, 1);
      expect(summary.studySessionsCount, 1);
      expect(summary.weeklyExamsCount, 1);
      expect(summary.weaknessesCount, 1);
      expect(summary.cachedDictionaryCount, 1);

      expect(preferences.dailyGoalMinutes, 45);
      expect(preferences.ttsSpeed, 0.7);
      expect(preferences.currentLektionNumber, 4);

      final restoredCards = await db.query(DatabaseSchema.leitnerCardsTable);
      expect(restoredCards.first['word'], 'Gemütlichkeit');
      expect(restoredCards.first['box'], 3);
    },
  );

  test('rejects invalid backup schemaVersion without mutating data', () async {
    final db = await appDatabase.database;
    await db.insert(DatabaseSchema.leitnerCardsTable, <String, Object?>{
      'word': 'KeepMe',
      'persian_meaning': 'نگه دار',
      'box': 1,
      'next_review_date': '2026-12-27',
      'created_at': DateTime.utc(2026, 12, 27).toIso8601String(),
    });

    final badJson = jsonEncode(<String, Object?>{'schemaVersion': 999});
    final result = await backupService.restoreBackupJson(badJson);
    expect(result.failureOrNull, isA<ValidationFailure>());

    final remaining = await db.query(DatabaseSchema.leitnerCardsTable);
    expect(remaining, hasLength(1));
    expect(remaining.first['word'], 'KeepMe');
  });
}
