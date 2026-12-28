import 'dart:convert';
import 'dart:io';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/core/network/gemini_client.dart';
import 'package:deutschflow/core/services/preferences_service.dart';
import 'package:deutschflow/core/services/secure_storage_service.dart';
import 'package:deutschflow/features/book/data/curriculum_repository_impl.dart';
import 'package:deutschflow/features/vocab/data/dictionary_repository_impl.dart';
import 'package:deutschflow/features/vocab/domain/entities/dictionary_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _InMemorySecureStorage implements KeyValueSecureStorage {
  final Map<String, String> _data = <String, String>{};

  @override
  Future<void> delete({required String key}) async => _data.remove(key);

  @override
  Future<String?> read({required String key}) async => _data[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _data[key] = value;
  }
}

String _geminiEnvelope(String innerJson) {
  return jsonEncode(<String, Object?>{
    'candidates': <Map<String, Object?>>[
      <String, Object?>{
        'content': <String, Object?>{
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': innerJson},
          ],
        },
      },
    ],
  });
}

void main() {
  late AppDatabase appDatabase;
  late _InMemorySecureStorage secureStorageRaw;
  late SecureStorageService secureStorage;
  late PreferencesService preferences;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    preferences = PreferencesService(prefs);
    secureStorageRaw = _InMemorySecureStorage();
    secureStorage = SecureStorageService(secureStorageRaw);

    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => <String>[
        await File('assets/curriculum/menschen_a2_1.json').readAsString(),
      ],
      starterDictionaryLoader: () async =>
          File('assets/dictionary/starter_a1_a2.json').readAsString(),
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('buildFts5MatchQuery sanitizes punctuation and appends prefix *', () {
    expect(DictionaryRepositoryImpl.buildFts5MatchQuery('E-Mail?'), 'E* Mail*');
    expect(DictionaryRepositoryImpl.buildFts5MatchQuery('  Öffn  '), 'Öffn*');
    expect(DictionaryRepositoryImpl.buildFts5MatchQuery('?!*'), isEmpty);
  });

  test('performs instant FTS5 prefix search for German and Persian', () async {
    final repo = DictionaryRepositoryImpl(
      appDatabase: appDatabase,
      geminiClient: GeminiClient(
        httpClient: MockClient(
          (_) async => throw StateError('No network call expected'),
        ),
      ),
      secureStorage: secureStorage,
      preferences: preferences,
      externalDbFactory: databaseFactoryFfi,
    );

    final germanPrefix = await repo.searchOffline('Bahnh');
    expect(germanPrefix.isSuccess, isTrue);
    expect(germanPrefix.valueOrNull!.any((e) => e.word == 'Bahnhof'), isTrue);

    final umlaut = await repo.searchOffline('Öffnungs');
    expect(umlaut.isSuccess, isTrue);
    expect(umlaut.valueOrNull!.any((e) => e.word == 'Öffnungszeiten'), isTrue);

    final persian = await repo.searchOffline('داروخانه');
    expect(persian.isSuccess, isTrue);
    expect(persian.valueOrNull!.any((e) => e.word == 'Apotheke'), isTrue);
  });

  test('AI Deep Lookup returns ApiKeyMissingFailure when key unset', () async {
    final repo = DictionaryRepositoryImpl(
      appDatabase: appDatabase,
      geminiClient: GeminiClient(
        httpClient: MockClient(
          (_) async => throw StateError('Should not hit network'),
        ),
      ),
      secureStorage: secureStorage,
      preferences: preferences,
      externalDbFactory: databaseFactoryFfi,
    );

    final result = await repo.lookupWithAiAndCache('Sehnsucht');
    expect(result.failureOrNull, isA<ApiKeyMissingFailure>());
  });

  test('AI Deep Lookup caches result locally and serves future offline searches', () async {
    await secureStorage.writeGeminiApiKey('mock-api-key');
    var callCount = 0;

    final geminiClient = GeminiClient(
      httpClient: MockClient((_) async {
        callCount++;
        return http.Response(
          _geminiEnvelope(
            jsonEncode(<String, Object?>{
              'word': 'Sehnsucht',
              'article': 'die',
              'plural': 'die Sehnsüchte',
              'verb_forms': null,
              'persian_meaning': 'دلتنگی عمیق',
              'example_de': 'Sie hat Sehnsucht nach ihrer Heimat.',
              'example_fa': 'او دلتنگ وطنش است.',
            }),
          ),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }),
    );
    addTearDown(geminiClient.dispose);

    final repo = DictionaryRepositoryImpl(
      appDatabase: appDatabase,
      geminiClient: geminiClient,
      secureStorage: secureStorage,
      preferences: preferences,
      externalDbFactory: databaseFactoryFfi,
    );

    final lookup = await repo.lookupWithAiAndCache('Sehnsucht');
    expect(lookup.isSuccess, isTrue);
    expect(callCount, 1);
    final cachedEntry = lookup.valueOrNull!;
    expect(cachedEntry.word, 'Sehnsucht');
    expect(cachedEntry.article, 'die');
    expect(cachedEntry.source, DictionarySource.aiCache);

    // Subsequent offline FTS5 search hits the local cache with 0 network calls.
    final offlineHit = await repo.searchOffline('Sehnsucht');
    expect(offlineHit.isSuccess, isTrue);
    expect(offlineHit.valueOrNull, hasLength(1));
    expect(offlineHit.valueOrNull!.first.source, DictionarySource.aiCache);
    expect(callCount, 1);

    // Duplicate-safe add to Leitner Box 1.
    final today = DateTime(2026, 12, 27);
    final addFirst = await repo.addEntryToLeitner(cachedEntry, today: today);
    expect(addFirst.isSuccess, isTrue);
    final addSecond = await repo.addEntryToLeitner(cachedEntry, today: today);
    expect(addSecond.failureOrNull, isA<ValidationFailure>());
  });

  test('imports external SQLite dictionary file and rejects unrecognized schema', () async {
    final tempDir = await Directory.systemTemp.createTemp('glasklar_dict_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final validPath = p.join(tempDir.path, 'valid_dict.db');
    final validDb = await databaseFactoryFfi.openDatabase(validPath);
    await validDb.execute(
      'CREATE TABLE words (word TEXT, article TEXT, plural TEXT, meaning TEXT)',
    );
    await validDb.insert('words', <String, Object?>{
      'word': 'Fernweh',
      'article': 'das',
      'plural': null,
      'meaning': 'اشتیاق به سفر و دوردست',
    });
    await validDb.insert('words', <String, Object?>{
      'word': 'Bahnhof',
      'article': 'der',
      'plural': 'die Bahnhöfe',
      'meaning': 'duplicate should skip',
    });
    await validDb.close();

    final invalidPath = p.join(tempDir.path, 'invalid.db');
    final invalidDb = await databaseFactoryFfi.openDatabase(invalidPath);
    await invalidDb.execute('CREATE TABLE unrelated (foo TEXT)');
    await invalidDb.close();

    final repo = DictionaryRepositoryImpl(
      appDatabase: appDatabase,
      geminiClient: GeminiClient(
        httpClient: MockClient(
          (_) async => throw StateError('No network expected'),
        ),
      ),
      secureStorage: secureStorage,
      preferences: preferences,
      externalDbFactory: databaseFactoryFfi,
    );

    final badImport = await repo.importExternalSqliteDb(invalidPath);
    expect(badImport.failureOrNull, isA<ValidationFailure>());

    final goodImport = await repo.importExternalSqliteDb(validPath);
    expect(goodImport.isSuccess, isTrue);
    expect(goodImport.valueOrNull!.addedCount, 1);
    expect(goodImport.valueOrNull!.skippedCount, 1);

    final hit = await repo.searchOffline('Fernweh');
    expect(hit.valueOrNull!.first.source, DictionarySource.imported);
  });

  test('non-FTS5 fallback supports seeding, createCustomBook, umlaut/Persian search, and AI cache', () async {
    final noFtsDb = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => <String>[
        await File('assets/curriculum/menschen_a2_1.json').readAsString(),
        await File('assets/curriculum/menschen_a2_2.json').readAsString(),
      ],
      starterDictionaryLoader: () async =>
          File('assets/dictionary/starter_a1_a2.json').readAsString(),
      enableFts5: false,
    );
    addTearDown(noFtsDb.close);

    final db = await noFtsDb.database;
    expect(noFtsDb.isFts5Available, isFalse);

    // Confirm no FTS5 virtual table or sync triggers exist.
    final ftsObjects = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE name = ? OR type = 'trigger'",
      <Object?>[DatabaseSchema.dictionaryFtsTable],
    );
    expect(ftsObjects, isEmpty);

    // Curriculum seeding + createCustomBook succeed cleanly without FTS5.
    final curriculumRepo = CurriculumRepositoryImpl(noFtsDb);
    final books = (await curriculumRepo.getBooks()).valueOrNull!;
    expect(books, hasLength(2));
    final created = await curriculumRepo.createCustomBook(
      title: 'Menschen B1.1',
      cefrLevel: 'B1.1',
    );
    expect(created.isSuccess, isTrue);

    // Starter dictionary seeded with normalized values.
    await secureStorage.writeGeminiApiKey('mock-key');
    final geminiClient = GeminiClient(
      httpClient: MockClient(
        (_) async => http.Response(
          _geminiEnvelope(
            jsonEncode(<String, Object?>{
              'word': 'Übung',
              'article': 'die',
              'plural': 'die Übungen',
              'persian_meaning': 'تمرین',
            }),
          ),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        ),
      ),
    );
    addTearDown(geminiClient.dispose);

    final repo = DictionaryRepositoryImpl(
      appDatabase: noFtsDb,
      geminiClient: geminiClient,
      secureStorage: secureStorage,
      preferences: preferences,
      externalDbFactory: databaseFactoryFfi,
    );

    expect((await repo.getEntryCount()).valueOrNull, greaterThanOrEqualTo(300));

    // German prefix & diacritic-folded queries.
    expect(
      (await repo.searchOffline('Bahnh')).valueOrNull!
          .any((e) => e.word == 'Bahnhof'),
      isTrue,
    );
    expect(
      (await repo.searchOffline('offnungs')).valueOrNull!
          .any((e) => e.word == 'Öffnungszeiten'),
      isTrue,
    );
    expect(
      (await repo.searchOffline('strasse')).valueOrNull!
          .any((e) => e.word == 'Straße'),
      isTrue,
    );
    expect(
      (await repo.searchOffline('داروخانه')).valueOrNull!
          .any((e) => e.word == 'Apotheke'),
      isTrue,
    );

    // AI Deep Lookup caches locally and is immediately searchable without FTS5.
    final aiLookup = await repo.lookupWithAiAndCache('Übung');
    expect(aiLookup.isSuccess, isTrue);
    final cachedHit = (await repo.searchOffline('ubung')).valueOrNull!;
    expect(cachedHit.any((e) => e.word == 'Übung'), isTrue);
  });
}
