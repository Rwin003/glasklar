import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deutschflow/core/database/app_database.dart';
import 'package:deutschflow/core/database/database_schema.dart';
import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/core/network/gemini_client.dart';
import 'package:deutschflow/core/services/preferences_service.dart';
import 'package:deutschflow/core/services/secure_storage_service.dart';
import 'package:deutschflow/features/book/data/curriculum_repository_impl.dart';
import 'package:deutschflow/features/book/data/pdf_lektion_import_service.dart';
import 'package:deutschflow/features/book/domain/entities/curriculum_book_pack.dart';
import 'package:deutschflow/features/book/domain/entities/pdf_lektion_import.dart';
import 'package:deutschflow/features/vocab/data/dictionary_repository_impl.dart';
import 'package:deutschflow/features/vocab/domain/entities/dictionary_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _InMemorySecureStorage implements KeyValueSecureStorage {
  final Map<String, String> _map = <String, String>{};

  @override
  Future<void> delete({required String key}) async => _map.remove(key);

  @override
  Future<String?> read({required String key}) async => _map[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _map[key] = value;
  }
}

String _envelope(Map<String, Object?> payload) => jsonEncode(<String, Object?>{
  'candidates': <Map<String, Object?>>[
    <String, Object?>{
      'content': <String, Object?>{
        'parts': <Map<String, Object?>>[
          <String, Object?>{'text': jsonEncode(payload)},
        ],
      },
    },
  ],
});

Map<String, Object?> _sampleExtractedPayload() => <String, Object?>{
  'number': 13,
  'title': 'Rund ums Wohnen',
  'grammar_topics': <String>[
    'Wechselpräpositionen — حروف اضافه دوحالته',
    'Relativsätze — جملات موصولی',
  ],
  'roleplay_scenario': 'Du besichtigst eine neue Wohnung in München.',
  'vocabulary': <Map<String, Object?>>[
    <String, Object?>{
      'word': 'die Mietwohnung',
      'article': 'die',
      'plural': 'die Mietwohnungen',
      'verb_forms': null,
      'persian_meaning': 'آپارتمان اجاره‌ای',
      'example_de': 'Die Mietwohnung ist hell und ruhig.',
      'example_fa': 'آپارتمان اجاره‌ای روشن و آرام است.',
    },
    <String, Object?>{
      'word': 'Mietwohnung',
      'article': 'die',
      'persian_meaning': 'duplicate should be stripped',
    },
    <String, Object?>{
      'word': 'umziehen',
      'article': null,
      'verb_forms': 'zieht um · zog um · ist umgezogen',
      'persian_meaning': 'اسباب‌کشی کردن',
    },
  ],
};

void main() {
  late SecureStorageService secureStorage;
  late PreferencesService preferences;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    preferences = PreferencesService(prefs);
    secureStorage = SecureStorageService(_InMemorySecureStorage());
    await secureStorage.writeGeminiApiKey('test-pdf-key');
  });

  test(
    'small PDF sends inline_data base64 without calling Files API',
    () async {
      var uploadCalled = false;
      late Map<String, dynamic> sentBody;

      final client = GeminiClient(
        httpClient: MockClient((request) async {
          if (request.url.path.contains('/upload/')) {
            uploadCalled = true;
          }
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            _envelope(_sampleExtractedPayload()),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }),
      );
      addTearDown(client.dispose);

      final service = PdfLektionImportService(
        geminiClient: client,
        secureStorage: secureStorage,
        preferences: preferences,
        inlineThresholdBytes: 100,
        maxPdfBytes: 500,
      );

      final stages = <PdfExtractionStage>[];
      final pdfBytes = Uint8List.fromList(List<int>.filled(64, 42));
      final result = await service.extractLektionFromPdf(
        pdfBytes: pdfBytes,
        fileName: 'lektion13.pdf',
        lektionNumber: 13,
        startPage: 10,
        endPage: 16,
        topicHint: 'Wohnen',
        onStageChanged: stages.add,
      );

      expect(result.isSuccess, isTrue);
      expect(uploadCalled, isFalse);
      expect(stages, <PdfExtractionStage>[PdfExtractionStage.analyzing]);

      final contents = sentBody['contents'] as List<dynamic>;
      final parts =
          (contents.first as Map<String, dynamic>)['parts'] as List<dynamic>;
      final inlineData =
          (parts.first as Map<String, dynamic>)['inline_data']
              as Map<String, dynamic>;
      expect(inlineData['mime_type'], 'application/pdf');
      expect(inlineData['data'], base64Encode(pdfBytes));

      final genConfig = sentBody['generationConfig'] as Map<String, dynamic>;
      expect(genConfig['maxOutputTokens'], 8192);

      final draft = result.valueOrNull!;
      expect(draft.number, 13);
      expect(draft.title, 'Rund ums Wohnen');
      // Strips duplicated "die " prefix and removes duplicate entry.
      expect(draft.vocabulary, hasLength(2));
      expect(draft.vocabulary.first.word, 'Mietwohnung');
      expect(draft.vocabulary.first.article, 'die');
    },
  );

  test('large PDF uses Files API upload, sends file_data URI, and deletes remote file', () async {
    final calls = <String>[];
    late Map<String, dynamic> generateBody;

    final client = GeminiClient(
      filePollInterval: Duration.zero,
      httpClient: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.method == 'POST' &&
            request.url.path == '/upload/v1beta/files' &&
            request.url.queryParameters.isEmpty) {
          return http.Response(
            '',
            200,
            headers: const <String, String>{
              'x-goog-upload-url': 'https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=big1',
            },
          );
        }
        if (request.method == 'POST' &&
            request.url.queryParameters['upload_id'] == 'big1') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'file': <String, Object?>{
                'name': 'files/big-pdf-99',
                'uri': 'https://generativelanguage.googleapis.com/v1beta/files/big-pdf-99',
                'mimeType': 'application/pdf',
                'state': 'ACTIVE',
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith(':generateContent')) {
          generateBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            _envelope(_sampleExtractedPayload()),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/v1beta/files/big-pdf-99') {
          return http.Response('', 200);
        }
        return http.Response('unexpected', 500);
      }),
    );
    addTearDown(client.dispose);

    final service = PdfLektionImportService(
      geminiClient: client,
      secureStorage: secureStorage,
      preferences: preferences,
      inlineThresholdBytes: 50,
      maxPdfBytes: 500,
    );

    final stages = <PdfExtractionStage>[];
    final result = await service.extractLektionFromPdf(
      pdfBytes: Uint8List.fromList(List<int>.filled(120, 7)),
      fileName: 'full_book.pdf',
      lektionNumber: 13,
      onStageChanged: stages.add,
    );

    expect(result.isSuccess, isTrue);
    expect(stages, <PdfExtractionStage>[
      PdfExtractionStage.uploading,
      PdfExtractionStage.analyzing,
    ]);

    final contents = generateBody['contents'] as List<dynamic>;
    final parts =
        (contents.first as Map<String, dynamic>)['parts'] as List<dynamic>;
    final fileData =
        (parts.first as Map<String, dynamic>)['file_data']
            as Map<String, dynamic>;
    expect(fileData['mime_type'], 'application/pdf');
    expect(
      fileData['file_uri'],
      'https://generativelanguage.googleapis.com/v1beta/files/big-pdf-99',
    );
    expect(calls.last, 'DELETE /v1beta/files/big-pdf-99');
  });

  test(
    'cleans up uploaded remote file even when generateContent fails',
    () async {
      var deleted = false;
      final client = GeminiClient(
        filePollInterval: Duration.zero,
        httpClient: MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/upload/v1beta/files' &&
              request.url.queryParameters.isEmpty) {
            return http.Response(
              '',
              200,
              headers: const <String, String>{
                'x-goog-upload-url': 'https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=err1',
              },
            );
          }
          if (request.url.queryParameters['upload_id'] == 'err1') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'file': <String, Object?>{
                  'name': 'files/err-pdf',
                  'uri': 'https://generativelanguage.googleapis.com/v1beta/files/err-pdf',
                  'mimeType': 'application/pdf',
                  'state': 'ACTIVE',
                },
              }),
              200,
            );
          }
          if (request.url.path.endsWith(':generateContent')) {
            return http.Response(
              jsonEncode(<String, Object?>{
                'error': <String, Object?>{'message': 'Server busy'},
              }),
              500,
            );
          }
          if (request.method == 'DELETE' &&
              request.url.path == '/v1beta/files/err-pdf') {
            deleted = true;
            return http.Response('', 200);
          }
          return http.Response('unexpected', 500);
        }),
      );
      addTearDown(client.dispose);

      final service = PdfLektionImportService(
        geminiClient: client,
        secureStorage: secureStorage,
        preferences: preferences,
        inlineThresholdBytes: 10,
        maxPdfBytes: 200,
      );

      final result = await service.extractLektionFromPdf(
        pdfBytes: Uint8List.fromList(List<int>.filled(50, 9)),
        fileName: 'big.pdf',
        lektionNumber: 2,
      );

      expect(result.failureOrNull, isA<ApiFailure>());
      expect(deleted, isTrue);
    },
  );

  test('rejects PDFs over size limit and invalid extracted payloads', () async {
    final service = PdfLektionImportService(
      geminiClient: GeminiClient(
        httpClient: MockClient(
          (_) async => throw StateError('No HTTP call expected'),
        ),
      ),
      secureStorage: secureStorage,
      preferences: preferences,
      inlineThresholdBytes: 10,
      maxPdfBytes: 20,
    );

    final oversized = await service.extractLektionFromPdf(
      pdfBytes: Uint8List.fromList(List<int>.filled(25, 1)),
      fileName: 'huge.pdf',
      lektionNumber: 1,
    );
    expect(oversized.failureOrNull, isA<ValidationFailure>());

    final missingTitle = PdfLektionImportService.parseExtractedLektionJson(
      <String, Object?>{
        'number': 1,
        'grammar_topics': <String>['Perfekt'],
      },
      fallbackNumber: 1,
    );
    expect(missingTitle.failureOrNull, isA<ParseFailure>());

    final emptyContent = PdfLektionImportService.parseExtractedLektionJson(
      <String, Object?>{
        'number': 1,
        'title': 'Empty Lektion',
        'grammar_topics': <String>[],
        'vocabulary': <Object?>[],
      },
      fallbackNumber: 1,
    );
    expect(emptyContent.failureOrNull, isA<ParseFailure>());
  });

  test('saveExtractedLektion saves to lektions, book_vocab, FTS5 dictionary, and optional Leitner with merge/overwrite', () async {
    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => <String>[
        await File('assets/curriculum/menschen_a2_1.json').readAsString(),
      ],
      starterDictionaryLoader: () async =>
          File('assets/dictionary/starter_a1_a2.json').readAsString(),
    );
    addTearDown(appDatabase.close);

    final curriculumRepo = CurriculumRepositoryImpl(appDatabase);
    final dictionaryRepo = DictionaryRepositoryImpl(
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

    final books = (await curriculumRepo.getBooks()).valueOrNull!;
    final bookId = books.first.id;
    final today = DateTime(2026, 12, 27);

    const entry = LektionPackEntry(
      number: 25,
      title: 'Kultur & Musik',
      grammarTopics: <String>['Präteritum — گذشته ساده'],
      roleplayScenario: 'Du sprichst über ein Konzert.',
      vocabulary: <VocabPackEntry>[
        VocabPackEntry(
          word: 'Konzertsaal',
          article: 'der',
          plural: 'die Konzertsäle',
          persianMeaning: 'تالار کنسرت',
          exampleDe: 'Der Konzertsaal ist ausverkauft.',
          exampleFa: 'بلیت‌های تالار کنسرت تمام شده است.',
        ),
      ],
    );

    final saved = await curriculumRepo.saveExtractedLektion(
      bookId: bookId,
      lektion: entry,
      conflictStrategy: LektionConflictStrategy.merge,
      addToLeitner: true,
      today: today,
    );

    expect(saved.isSuccess, isTrue);
    final summary = saved.valueOrNull!;
    expect(summary.savedVocabCount, 1);
    expect(summary.dictionaryAddedCount, 1);
    expect(summary.leitnerAddedCount, 1);

    // Immediately searchable offline via SQLite FTS5 with source = 'imported'.
    final ftsHit = await dictionaryRepo.searchOffline('Konzertsaal');
    expect(ftsHit.isSuccess, isTrue);
    expect(ftsHit.valueOrNull, isNotEmpty);
    expect(ftsHit.valueOrNull!.first.source, DictionarySource.imported);

    // Merge strategy adds new grammar/vocab and keeps existing Leitner card deduped.
    const mergedEntry = LektionPackEntry(
      number: 25,
      title: 'Kultur & Musik',
      grammarTopics: <String>['Relativsätze — جملات موصولی'],
      roleplayScenario: '',
      vocabulary: <VocabPackEntry>[
        VocabPackEntry(
          word: 'Konzertsaal',
          article: 'der',
          persianMeaning: 'تالار کنسرت',
        ),
        VocabPackEntry(
          word: 'Orchester',
          article: 'das',
          persianMeaning: 'ارکستر',
        ),
      ],
    );

    final merged = await curriculumRepo.saveExtractedLektion(
      bookId: bookId,
      lektion: mergedEntry,
      conflictStrategy: LektionConflictStrategy.merge,
      addToLeitner: true,
      today: today,
    );
    expect(merged.valueOrNull!.savedVocabCount, 1);
    expect(merged.valueOrNull!.leitnerAddedCount, 1);
    expect(merged.valueOrNull!.leitnerSkippedCount, 1);

    final afterMerge = (await curriculumRepo.findLektionByNumber(
      bookId: bookId,
      number: 25,
    )).valueOrNull!;
    expect(afterMerge.grammarTopics, hasLength(2));
    expect(afterMerge.vocabCount, 2);

    // Overwrite strategy replaces grammar topics and book_vocab rows cleanly.
    const overwriteEntry = LektionPackEntry(
      number: 25,
      title: 'Musikfestival',
      grammarTopics: <String>['Passiv Präsens'],
      roleplayScenario: 'Neues Szenario.',
      vocabulary: <VocabPackEntry>[
        VocabPackEntry(word: 'Bühne', article: 'die', persianMeaning: 'صحنه'),
      ],
    );
    final overwritten = await curriculumRepo.saveExtractedLektion(
      bookId: bookId,
      lektion: overwriteEntry,
      conflictStrategy: LektionConflictStrategy.overwrite,
      addToLeitner: false,
      today: today,
    );
    expect(overwritten.isSuccess, isTrue);

    final afterOverwrite = (await curriculumRepo.findLektionByNumber(
      bookId: bookId,
      number: 25,
    )).valueOrNull!;
    expect(afterOverwrite.title, 'Musikfestival');
    expect(afterOverwrite.grammarTopics, <String>['Passiv Präsens']);
    expect(afterOverwrite.vocabCount, 1);

    final db = await appDatabase.database;
    final leitnerRows = await db.query(DatabaseSchema.leitnerCardsTable);
    expect(leitnerRows, hasLength(2));
  });

  test('strict duplicate-ignoring merge normalizes leading articles and diacritics across book_vocab, dictionary_entries, and leitner_cards', () async {
    final appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      pathOverride: inMemoryDatabasePath,
      curriculumPackLoader: () async => <String>[
        await File('assets/curriculum/menschen_a2_1.json').readAsString(),
      ],
      starterDictionaryLoader: () async => '',
    );
    addTearDown(appDatabase.close);

    final curriculumRepo = CurriculumRepositoryImpl(appDatabase);
    final books = (await curriculumRepo.getBooks()).valueOrNull!;
    final bookId = books.first.id;
    final today = DateTime(2026, 12, 28);

    // Seed an existing Lektion 30 with article/diacritic words.
    final first = await curriculumRepo.saveExtractedLektion(
      bookId: bookId,
      lektion: const LektionPackEntry(
        number: 30,
        title: 'Alltag',
        grammarTopics: <String>['Perfekt'],
        roleplayScenario: 'Alltagssituation',
        vocabulary: <VocabPackEntry>[
          VocabPackEntry(word: 'Haus', article: 'das', persianMeaning: 'خانه'),
          VocabPackEntry(
            word: 'Straße',
            article: 'die',
            persianMeaning: 'خیابان',
          ),
          VocabPackEntry(
            word: 'Äpfel',
            article: 'die',
            persianMeaning: 'سیب‌ها',
          ),
        ],
      ),
      conflictStrategy: LektionConflictStrategy.merge,
      addToLeitner: true,
      today: today,
    );
    expect(first.isSuccess, isTrue);
    expect(first.valueOrNull!.savedVocabCount, 3);
    expect(first.valueOrNull!.skippedVocabCount, 0);

    // Re-import with duplicate variants ("das Haus", "strasse", "apfel") + 1 new word.
    final second = await curriculumRepo.saveExtractedLektion(
      bookId: bookId,
      lektion: const LektionPackEntry(
        number: 30,
        title: 'Alltag',
        grammarTopics: <String>['Perfekt'],
        roleplayScenario: 'Alltagssituation',
        vocabulary: <VocabPackEntry>[
          VocabPackEntry(
            word: 'das Haus',
            article: 'das',
            persianMeaning: 'خانه (تکراری)',
          ),
          VocabPackEntry(
            word: 'strasse',
            article: 'die',
            persianMeaning: 'خیابان (تکراری)',
          ),
          VocabPackEntry(word: 'Apfel', article: 'der', persianMeaning: 'سیب'),
          VocabPackEntry(
            word: 'Gelassenheit',
            article: 'die',
            persianMeaning: 'آرامش درونی',
          ),
        ],
      ),
      conflictStrategy: LektionConflictStrategy.merge,
      addToLeitner: true,
      today: today,
    );
    expect(second.isSuccess, isTrue);
    final summary = second.valueOrNull!;
    // All 3 normalized duplicates ("das Haus", "strasse", "Apfel" vs "Äpfel") are skipped;
    // only "Gelassenheit" is newly inserted.
    expect(summary.savedVocabCount, 1);
    expect(summary.skippedVocabCount, 3);
    expect(summary.leitnerAddedCount, 1);
    expect(summary.leitnerSkippedCount, 3);
    expect(
      summary.toSummaryMessage(),
      'Saved: +1 new word (3 duplicates skipped) · +1 to Leitner Box 1',
    );

    // Verify pluralization and singular duplicate wording too.
    final third = await curriculumRepo.saveExtractedLektion(
      bookId: bookId,
      lektion: const LektionPackEntry(
        number: 30,
        title: 'Alltag',
        grammarTopics: <String>[],
        roleplayScenario: '',
        vocabulary: <VocabPackEntry>[
          VocabPackEntry(
            word: 'apfel',
            article: 'der',
            persianMeaning: 'سیب (تکراری)',
          ),
          VocabPackEntry(
            word: 'Konzert',
            article: 'das',
            persianMeaning: 'کنسرت',
          ),
          VocabPackEntry(
            word: 'Museum',
            article: 'das',
            persianMeaning: 'موزه',
          ),
        ],
      ),
      conflictStrategy: LektionConflictStrategy.merge,
      addToLeitner: true,
      today: today,
    );
    expect(third.valueOrNull!.savedVocabCount, 2);
    expect(third.valueOrNull!.skippedVocabCount, 1);
    expect(
      third.valueOrNull!.toSummaryMessage(),
      'Saved: +2 new words (1 duplicate skipped) · +2 to Leitner Box 1',
    );

    final db = await appDatabase.database;
    final dictCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM ${DatabaseSchema.dictionaryEntriesTable} '
      'WHERE word_normalized = ?',
      <Object?>['haus'],
    );
    expect(dictCountRows.first['cnt'], 1);

    final leitnerCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM ${DatabaseSchema.leitnerCardsTable} '
      'WHERE LOWER(word) = ?',
      <Object?>['haus'],
    );
    expect(leitnerCountRows.first['cnt'], 1);
  });
}
