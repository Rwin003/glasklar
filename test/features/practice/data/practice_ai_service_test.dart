import 'dart:convert';
import 'dart:typed_data';

import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/core/network/gemini_client.dart';
import 'package:deutschflow/core/services/audio_recorder_service.dart';
import 'package:deutschflow/core/services/preferences_service.dart';
import 'package:deutschflow/core/services/secure_storage_service.dart';
import 'package:deutschflow/features/book/domain/entities/book_entities.dart';
import 'package:deutschflow/features/practice/data/practice_ai_service.dart';
import 'package:deutschflow/features/practice/domain/entities/roleplay_models.dart';
import 'package:deutschflow/features/practice/domain/entities/weekly_exam_models.dart';
import 'package:deutschflow/features/practice/domain/services/exam_scoring_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

String _envelope(Map<String, Object?> inner) {
  return jsonEncode(<String, Object?>{
    'candidates': <Map<String, Object?>>[
      <String, Object?>{
        'content': <String, Object?>{
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': jsonEncode(inner)},
          ],
        },
      },
    ],
  });
}

void main() {
  const curriculum = StudyCurriculumContext(
    activeBookTitle: 'Menschen A2.1',
    cefrLevel: 'A2.1',
    currentLektionNumber: 4,
    grammarTopics: <String>['Nebensätze mit weil', 'Wechselpräpositionen'],
    keyVocabulary: <String>['die Eigenschaft', 'der Teppich'],
    masteredPriorBooks: <String>[],
  );

  late SecureStorageService secureStorage;
  late PreferencesService preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    preferences = PreferencesService(prefs);
    secureStorage = SecureStorageService(_InMemorySecureStorage());
    await secureStorage.writeGeminiApiKey('test-key');
  });

  test(
    'sendRoleplayTurn injects curriculum, encodes audio, and parses JSON',
    () async {
      late Map<String, dynamic> sentBody;
      final geminiClient = GeminiClient(
        httpClient: MockClient((request) async {
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            _envelope(<String, Object?>{
              'reply_de': 'Sehr gern! Was möchten Sie trinken?',
              'reply_fa_hint': 'با کمال میل! چه چیزی میل دارید بنوشید؟',
              'user_transcript': 'Ich möchte einen Kaffee, weil ich müde bin.',
              'corrected_de': null,
              'feedback_fa': 'جمله‌ات کاملاً طبیعی و درست بود!',
              'suggested_vocab': <Map<String, Object?>>[
                <String, Object?>{
                  'word': 'Bestellung',
                  'article': 'die',
                  'plural': 'die Bestellungen',
                  'persian_meaning': 'سفارش',
                },
              ],
              'detected_weaknesses': <Map<String, Object?>>[
                <String, Object?>{
                  'tag': 'verb-endstellung-weil',
                  'description_fa': 'در جمله weil فعل در آخر جمله می‌آید.',
                },
              ],
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }),
      );
      addTearDown(geminiClient.dispose);

      final service = PracticeAiService(
        geminiClient: geminiClient,
        secureStorage: secureStorage,
        preferences: preferences,
      );

      final audioBytes = Uint8List.fromList(<int>[10, 20, 30, 40]);
      final result = await service.sendRoleplayTurn(
        scenario: RoleplayScenario.everydayScenarios.first,
        curriculum: curriculum,
        history: <RoleplayMessage>[
          RoleplayMessage(
            id: '1',
            isUser: false,
            textDe: 'Hallo!',
            timestamp: DateTime.utc(2026, 12, 27),
          ),
        ],
        userAudio: RecordedAudio(
          bytes: audioBytes,
          mimeType: 'audio/mp4',
          durationSeconds: 4,
        ),
      );

      expect(result.isSuccess, isTrue);
      final turn = result.valueOrNull!;
      expect(turn.replyDe, contains('trinken'));
      expect(turn.userTranscript, contains('Kaffee'));
      expect(turn.suggestedVocab, hasLength(1));
      expect(turn.suggestedVocab.first.article, 'die');
      expect(turn.detectedWeaknesses.first.tag, 'verb-endstellung-weil');

      final systemParts =
          (sentBody['systemInstruction'] as Map<String, dynamic>)['parts']
              as List<dynamic>;
      final systemText =
          (systemParts.first as Map<String, dynamic>)['text'] as String;
      expect(systemText, contains('Menschen A2.1'));
      expect(systemText, contains('Nebensätze mit weil'));

      final contents = sentBody['contents'] as List<dynamic>;
      expect(contents, hasLength(2)); // 1 history turn + 1 current audio turn
      final lastParts =
          (contents.last as Map<String, dynamic>)['parts'] as List<dynamic>;
      final inlineData =
          (lastParts[1] as Map<String, dynamic>)['inlineData']
              as Map<String, dynamic>;
      expect(inlineData['mimeType'], 'audio/mp4');
      expect(inlineData['data'], base64Encode(audioBytes));
    },
  );

  test('parseExamBlueprint and ExamScoringService work deterministically', () {
    final result = PracticeAiService.parseExamBlueprint(<String, Object?>{
      'lesen_passage_de': 'Anna wohnt in Berlin.',
      'lesen_questions': <Map<String, Object?>>[
        <String, Object?>{
          'prompt_de': 'Wo wohnt Anna?',
          'options': <String>['In Berlin', 'In Wien', 'In Bern'],
          'correct_index': 0,
        },
        <String, Object?>{
          'prompt_de': 'Wohnt Anna in Wien?',
          'options': <String>['Richtig', 'Falsch'],
          'correct_index': 1,
        },
      ],
      'hoeren_script_de': 'Der Zug fährt um acht Uhr ab.',
      'hoeren_questions': <Map<String, Object?>>[
        <String, Object?>{
          'prompt_de': 'Wann fährt der Zug ab?',
          'options': <String>['7 Uhr', '8 Uhr'],
          'correct_index': 1,
        },
      ],
      'schreiben_prompt_de': 'Schreiben Sie eine E-Mail.',
      'schreiben_bullets': <String>['Grund', 'Zeit'],
      'sprechen_prompt_de': 'Erzählen Sie über Ihr Wochenende.',
      'sprechen_bullets': <String>['Wo', 'Mit wem'],
    });

    expect(result.isSuccess, isTrue);
    final bp = result.valueOrNull!;
    expect(
      ExamScoringService.scoreQuestions(
        questions: bp.lesenQuestions,
        selectedIndices: const <int, int>{0: 0, 1: 0},
      ),
      50,
    );
    expect(
      ExamScoringService.scoreQuestions(
        questions: bp.hoerenQuestions,
        selectedIndices: const <int, int>{0: 1},
      ),
      100,
    );
  });

  test('parseSkillEvaluation clamps score and rejects missing feedback', () {
    final valid = PracticeAiService.parseSkillEvaluation(<String, Object?>{
      'score': 125,
      'transcript': 'Ich gehe ins Kino.',
      'feedback_fa': 'تلفظ خوب بود.',
    });
    expect(valid.isSuccess, isTrue);
    expect(valid.valueOrNull!.score, 100);

    final invalid = PracticeAiService.parseSkillEvaluation(<String, Object?>{
      'score': 80,
    });
    expect(invalid.failureOrNull, isA<ParseFailure>());
  });

  test('returns ApiKeyMissingFailure when API key is removed', () async {
    await secureStorage.deleteGeminiApiKey();
    final service = PracticeAiService(
      geminiClient: GeminiClient(
        httpClient: MockClient(
          (_) async => throw StateError('No network expected'),
        ),
      ),
      secureStorage: secureStorage,
      preferences: preferences,
    );

    final res = await service.generateWeeklyExam(
      curriculum: curriculum,
      topWeaknesses: const <WeaknessRecord>[],
    );
    expect(res.failureOrNull, isA<ApiKeyMissingFailure>());
  });
}
