import 'dart:convert';
import 'dart:typed_data';

import 'package:deutschflow/core/constants/app_constants.dart';
import 'package:deutschflow/core/error/failure.dart';
import 'package:deutschflow/core/network/gemini_client.dart';
import 'package:deutschflow/core/network/gemini_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _geminiEnvelope(String innerText) {
  return jsonEncode(<String, Object?>{
    'candidates': <Map<String, Object?>>[
      <String, Object?>{
        'content': <String, Object?>{
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': innerText},
          ],
        },
      },
    ],
  });
}

String _modelsPayload(List<Map<String, Object?>> models) {
  return jsonEncode(<String, Object?>{'models': models});
}

void main() {
  test('returns ApiKeyMissingFailure when API key is null or empty', () async {
    final client = GeminiClient(
      httpClient: MockClient(
        (_) async => throw StateError('Should not make HTTP request'),
      ),
    );
    addTearDown(client.dispose);

    final result = await client.generateStructuredJson(
      apiKey: '   ',
      model: AppConstants.defaultGeminiModel,
      parts: const <GeminiPart>[GeminiTextPart('hello')],
    );

    expect(result.failureOrNull, isA<ApiKeyMissingFailure>());
  });

  test('normalizeModelId strips repeated models/ prefixes and trims', () {
    expect(
      GeminiClient.normalizeModelId('  models/gemini-2.5-flash  '),
      'gemini-2.5-flash',
    );
    expect(
      GeminiClient.normalizeModelId('/models/models/gemini-flash-latest/'),
      'gemini-flash-latest',
    );
    expect(
      GeminiClient.normalizeModelId('   '),
      AppConstants.defaultGeminiModel,
    );
    expect(GeminiClient.isDeprecatedModelId('gemini-2.5-flash'), isTrue);
    expect(GeminiClient.isDeprecatedModelId('gemini-1.5-flash'), isTrue);
    expect(GeminiClient.isDeprecatedModelId('gemini-flash-latest'), isFalse);
  });

  test('sends x-goog-api-key header, normalized URL, JSON config, and base64 audio', () async {
    late http.Request capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        _geminiEnvelope('{"reply_de":"Sehr gut!","score":92}'),
        200,
        headers: const <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });
    final client = GeminiClient(httpClient: mockClient);
    addTearDown(client.dispose);

    final audioBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
    final result = await client.generateStructuredJson(
      apiKey: 'test-secret-key',
      model: 'models/gemini-flash-latest',
      systemInstruction: 'Speak German at A2 level.',
      parts: <GeminiPart>[
        const GeminiTextPart('Evaluate my answer.'),
        GeminiAudioPart(mimeType: 'audio/m4a', bytes: audioBytes),
      ],
    );

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull?['reply_de'], 'Sehr gut!');
    expect(result.valueOrNull?['score'], 92);

    expect(capturedRequest.headers['x-goog-api-key'], 'test-secret-key');
    expect(
      capturedRequest.url.toString(),
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent',
    );
    expect(capturedRequest.url.toString(), isNot(contains('models/models/')));
    expect(capturedRequest.url.toString(), isNot(contains('test-secret-key')));

    final body = jsonDecode(capturedRequest.body) as Map<String, dynamic>;
    final config = body['generationConfig'] as Map<String, dynamic>;
    expect(config['responseMimeType'], 'application/json');

    final contents = body['contents'] as List<dynamic>;
    final parts =
        (contents.first as Map<String, dynamic>)['parts'] as List<dynamic>;
    final audioPart = parts[1] as Map<String, dynamic>;
    final inlineData = audioPart['inlineData'] as Map<String, dynamic>;
    expect(inlineData['mimeType'], 'audio/m4a');
    expect(inlineData['data'], base64Encode(audioBytes));
  });

  test(
    'listAvailableModels filters generateContent chat models and strips prefix',
    () async {
      late http.Request capturedRequest;
      final client = GeminiClient(
        httpClient: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            _modelsPayload(<Map<String, Object?>>[
              <String, Object?>{
                'name': 'models/text-embedding-004',
                'displayName': 'Text Embedding',
                'supportedGenerationMethods': <String>['embedContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-embedding-exp',
                'displayName': 'Gemini Embedding',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/imagen-3.0-generate-002',
                'displayName': 'Imagen 3',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/veo-2.0-generate-001',
                'displayName': 'Veo 2',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/aqa',
                'displayName': 'AQA',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-2.5-flash-tts',
                'displayName': 'TTS Only',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-2.5-flash',
                'displayName': 'Gemini 2.5 Flash',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-flash-latest',
                'displayName': 'Gemini Flash Latest',
                'supportedGenerationMethods': <String>['generateContent'],
              },
            ]),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.listAvailableModels(apiKey: 'live-key');
      expect(result.isSuccess, isTrue);
      expect(capturedRequest.headers['x-goog-api-key'], 'live-key');
      expect(capturedRequest.url.path, '/v1beta/models');

      final ids = result.valueOrNull!.map((m) => m.id).toList();
      expect(ids, <String>['gemini-flash-latest', 'gemini-2.5-flash']);
    },
  );

  test('pickBestDefaultFlashModel prioritizes newest stable Flash over latest/preview/2.5/1.5', () {
    final models = <GeminiModelInfo>[
      const GeminiModelInfo(id: 'gemini-1.5-flash', displayName: '1.5 Flash'),
      const GeminiModelInfo(id: 'gemini-2.5-flash', displayName: '2.5 Flash'),
      const GeminiModelInfo(
        id: 'gemini-3.0-flash-preview',
        displayName: '3.0 Preview',
      ),
      const GeminiModelInfo(
        id: 'gemini-flash-latest',
        displayName: 'Flash Latest',
      ),
      const GeminiModelInfo(
        id: 'gemini-3.0-flash',
        displayName: 'Gemini 3.0 Flash',
      ),
      const GeminiModelInfo(id: 'gemini-3.0-flash-image', displayName: 'Image'),
    ];

    expect(
      GeminiClient.pickBestDefaultFlashModel(models)?.id,
      'gemini-3.0-flash',
    );
    expect(
      GeminiClient.pickBestDefaultFlashModel(
        models.where((m) => m.id != 'gemini-3.0-flash').toList(),
      )?.id,
      'gemini-flash-latest',
    );
    expect(
      GeminiClient.pickBestDefaultFlashModel(const <GeminiModelInfo>[
        GeminiModelInfo(id: 'gemini-2.5-pro', displayName: 'Pro'),
      ])?.id,
      'gemini-2.5-pro',
    );
  });

  test('recovers transparently from 404 model mismatch by discovering and retrying once', () async {
    final requestedPaths = <String>[];
    String? persistedModel;
    List<GeminiModelInfo>? persistedList;

    final client = GeminiClient(
      onModelFallback: (newModel, discovered) async {
        persistedModel = newModel;
        persistedList = discovered;
      },
      httpClient: MockClient((request) async {
        requestedPaths.add('${request.method} ${request.url.path}');
        if (request.url.path ==
            '/v1beta/models/gemini-2.5-flash:generateContent') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'error': <String, Object?>{
                'message': 'models/gemini-2.5-flash is not found.',
              },
            }),
            404,
          );
        }
        if (request.url.path == '/v1beta/models') {
          return http.Response(
            _modelsPayload(<Map<String, Object?>>[
              <String, Object?>{
                'name': 'models/gemini-2.5-flash',
                'displayName': '2.5 Flash',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-flash-latest',
                'displayName': 'Flash Latest',
                'supportedGenerationMethods': <String>['generateContent'],
              },
            ]),
            200,
          );
        }
        if (request.url.path ==
            '/v1beta/models/gemini-flash-latest:generateContent') {
          return http.Response(
            _geminiEnvelope('{"status":"ok","recovered":true}'),
            200,
          );
        }
        return http.Response('unexpected', 500);
      }),
    );
    addTearDown(client.dispose);

    final result = await client.generateStructuredJson(
      apiKey: 'valid-key',
      model: 'gemini-2.5-flash',
      parts: const <GeminiPart>[GeminiTextPart('ping')],
    );

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull?['recovered'], isTrue);
    expect(persistedModel, 'gemini-flash-latest');
    expect(persistedList, hasLength(2));
    expect(requestedPaths, <String>[
      'POST /v1beta/models/gemini-2.5-flash:generateContent',
      'GET /v1beta/models',
      'POST /v1beta/models/gemini-flash-latest:generateContent',
    ]);
  });

  test('stops after a single fallback retry and prompts user to refresh in Settings', () async {
    var generateCalls = 0;
    final client = GeminiClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/v1beta/models') {
          return http.Response(
            _modelsPayload(<Map<String, Object?>>[
              <String, Object?>{
                'name': 'models/gemini-flash-latest',
                'displayName': 'Flash Latest',
                'supportedGenerationMethods': <String>['generateContent'],
              },
            ]),
            200,
          );
        }
        generateCalls++;
        return http.Response(
          jsonEncode(<String, Object?>{
            'error': <String, Object?>{'message': 'Model not found'},
          }),
          404,
        );
      }),
    );
    addTearDown(client.dispose);

    final result = await client.generateStructuredJson(
      apiKey: 'valid-key',
      model: 'gemini-2.5-flash',
      parts: const <GeminiPart>[GeminiTextPart('ping')],
    );

    expect(generateCalls, 2);
    expect(result.failureOrNull, isA<ApiFailure>());
    expect(result.failureOrNull!.message, contains('Refresh Models'));
  });

  test('uploads and deletes temporary files via Gemini Files API', () async {
    final calls = <String>[];
    final client = GeminiClient(
      filePollInterval: Duration.zero,
      httpClient: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.method == 'POST' &&
            request.url.path == '/upload/v1beta/files' &&
            request.url.queryParameters.isEmpty) {
          expect(request.headers['X-Goog-Upload-Protocol'], 'resumable');
          expect(request.headers['X-Goog-Upload-Command'], 'start');
          return http.Response(
            '',
            200,
            headers: const <String, String>{
              'x-goog-upload-url': 'https://generativelanguage.googleapis.com/upload/v1beta/files?upload_id=abc',
            },
          );
        }
        if (request.method == 'POST' &&
            request.url.queryParameters['upload_id'] == 'abc') {
          expect(request.headers['X-Goog-Upload-Command'], 'upload, finalize');
          return http.Response(
            jsonEncode(<String, Object?>{
              'file': <String, Object?>{
                'name': 'files/pdf-123',
                'uri': 'https://generativelanguage.googleapis.com/v1beta/files/pdf-123',
                'mimeType': 'application/pdf',
                'state': 'ACTIVE',
              },
            }),
            200,
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/v1beta/files/pdf-123') {
          return http.Response('', 200);
        }
        return http.Response('unexpected', 500);
      }),
    );
    addTearDown(client.dispose);

    final uploaded = await client.uploadFile(
      apiKey: 'secret',
      bytes: Uint8List.fromList(<int>[37, 80, 68, 70]),
      mimeType: 'application/pdf',
      displayName: 'menschen.pdf',
    );
    expect(uploaded.isSuccess, isTrue);
    expect(uploaded.valueOrNull!.name, 'files/pdf-123');

    await client.deleteUploadedFile(
      apiKey: 'secret',
      fileName: uploaded.valueOrNull!.name,
    );
    expect(calls, <String>[
      'POST /upload/v1beta/files',
      'POST /upload/v1beta/files',
      'DELETE /v1beta/files/pdf-123',
    ]);
  });

  test('strips markdown code fences before decoding JSON payload', () {
    final raw = _geminiEnvelope(
      '```json\n{"word":"Haus","article":"das"}\n```',
    );
    final result = GeminiClient.parseStructuredResponse(raw);

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull?['word'], 'Haus');
    expect(result.valueOrNull?['article'], 'das');
  });

  test(
    'maps HTTP error status codes to ApiFailure with server message',
    () async {
      final client = GeminiClient(
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, Object?>{
              'error': <String, Object?>{'message': 'API key not valid.'},
            }),
            401,
          ),
        ),
      );
      addTearDown(client.dispose);

      final result = await client.generateStructuredJson(
        apiKey: 'bad-key',
        model: AppConstants.defaultGeminiModel,
        parts: const <GeminiPart>[GeminiTextPart('ping')],
      );

      final failure = result.failureOrNull;
      expect(failure, isA<ApiFailure>());
      expect((failure! as ApiFailure).statusCode, 401);
      expect(failure.message, 'API key not valid.');
    },
  );

  test('returns ParseFailure when inner text is not valid JSON', () {
    final raw = _geminiEnvelope('not valid json {');
    final result = GeminiClient.parseStructuredResponse(raw);
    expect(result.failureOrNull, isA<ParseFailure>());
  });

  test('testConnection succeeds on valid JSON response', () async {
    final client = GeminiClient(
      httpClient: MockClient(
        (_) async => http.Response(_geminiEnvelope('{"status":"ok"}'), 200),
      ),
    );
    addTearDown(client.dispose);

    final result = await client.testConnection(
      apiKey: 'valid-key',
      model: AppConstants.defaultGeminiModel,
    );
    expect(result.valueOrNull, isTrue);
  });

  test('HTTP 503 high demand falls back to alternate Flash model without overwriting preference', () async {
    final calls = <String>[];
    var fallbackCallbackCalled = false;
    String? usedModel;

    final client = GeminiClient(
      overloadRetryDelay: Duration.zero,
      onModelFallback: (_, _) async {
        fallbackCallbackCalled = true;
      },
      httpClient: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.url.path == '/v1beta/models') {
          return http.Response(
            _modelsPayload(<Map<String, Object?>>[
              <String, Object?>{
                'name': 'models/gemini-flash-latest',
                'displayName': 'Flash Latest',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-3.0-flash-lite',
                'displayName': '3.0 Flash Lite',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-2.5-flash',
                'displayName': '2.5 Flash',
                'supportedGenerationMethods': <String>['generateContent'],
              },
            ]),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (request.url.path ==
            '/v1beta/models/gemini-flash-latest:generateContent') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'error': <String, Object?>{
                'code': 503,
                'status': 'UNAVAILABLE',
                'message': 'This model is currently experiencing high demand.',
              },
            }),
            503,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (request.url.path ==
            '/v1beta/models/gemini-3.0-flash-lite:generateContent') {
          return http.Response(
            _geminiEnvelope('{"ok":true}'),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        return http.Response('unexpected', 500);
      }),
    );
    addTearDown(client.dispose);

    final result = await client.generateStructuredJson(
      apiKey: 'live-key',
      model: 'gemini-flash-latest',
      parts: const <GeminiPart>[GeminiTextPart('ping')],
      onModelUsed: (m) => usedModel = m,
    );

    expect(result.isSuccess, isTrue);
    expect(result.valueOrNull?['ok'], isTrue);
    expect(usedModel, 'gemini-3.0-flash-lite');
    expect(fallbackCallbackCalled, isFalse);
    expect(calls, <String>[
      'POST /v1beta/models/gemini-flash-latest:generateContent',
      'GET /v1beta/models',
      'POST /v1beta/models/gemini-3.0-flash-lite:generateContent',
    ]);
  });

  test('HTTP 503 performs two-hop fallback reusing cached models without extra discovery calls', () async {
    var listCalls = 0;
    final generatePaths = <String>[];
    String? usedModel;

    final client = GeminiClient(
      overloadRetryDelay: Duration.zero,
      httpClient: MockClient((request) async {
        if (request.url.path == '/v1beta/models') {
          listCalls++;
          return http.Response(
            _modelsPayload(<Map<String, Object?>>[
              <String, Object?>{
                'name': 'models/gemini-flash-latest',
                'displayName': 'Flash Latest',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-3.0-flash-lite',
                'displayName': '3.0 Flash Lite',
                'supportedGenerationMethods': <String>['generateContent'],
              },
              <String, Object?>{
                'name': 'models/gemini-2.5-flash',
                'displayName': '2.5 Flash',
                'supportedGenerationMethods': <String>['generateContent'],
              },
            ]),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        generatePaths.add(request.url.path);
        if (request.url.path ==
            '/v1beta/models/gemini-2.5-flash:generateContent') {
          return http.Response(
            _geminiEnvelope('{"hop":2}'),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'error': <String, Object?>{
              'status': 'UNAVAILABLE',
              'message': 'Model overloaded',
            },
          }),
          503,
        );
      }),
    );
    addTearDown(client.dispose);

    // Populate cache first.
    final discovered = await client.listAvailableModels(apiKey: 'live-key');
    expect(discovered.isSuccess, isTrue);
    expect(listCalls, 1);

    final result = await client.generateStructuredJson(
      apiKey: 'live-key',
      model: 'gemini-flash-latest',
      parts: const <GeminiPart>[GeminiTextPart('ping')],
      onModelUsed: (m) => usedModel = m,
    );

    expect(result.isSuccess, isTrue);
    expect(usedModel, 'gemini-2.5-flash');
    expect(listCalls, 1);
    expect(generatePaths, <String>[
      '/v1beta/models/gemini-flash-latest:generateContent',
      '/v1beta/models/gemini-3.0-flash-lite:generateContent',
      '/v1beta/models/gemini-2.5-flash:generateContent',
    ]);
  });

  test('HTTP 503 returns graceful high-demand ApiFailure when all 2 fallbacks also fail', () async {
    var generateCalls = 0;
    var fallbackCallbackCalled = false;

    final client = GeminiClient(
      overloadRetryDelay: Duration.zero,
      cachedModelsProvider: () => const <GeminiModelInfo>[
        GeminiModelInfo(id: 'gemini-flash-latest', displayName: 'Latest'),
        GeminiModelInfo(id: 'gemini-3.0-flash-lite', displayName: 'Lite'),
        GeminiModelInfo(id: 'gemini-2.5-flash', displayName: '2.5 Flash'),
        GeminiModelInfo(id: 'gemini-2.0-flash', displayName: '2.0 Flash'),
      ],
      onModelFallback: (_, _) async {
        fallbackCallbackCalled = true;
      },
      httpClient: MockClient((request) async {
        generateCalls++;
        return http.Response(
          jsonEncode(<String, Object?>{
            'error': <String, Object?>{
              'status': 'UNAVAILABLE',
              'message': 'This model is currently experiencing high demand.',
            },
          }),
          503,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }),
    );
    addTearDown(client.dispose);

    final result = await client.generateStructuredJson(
      apiKey: 'live-key',
      model: 'gemini-flash-latest',
      parts: const <GeminiPart>[GeminiTextPart('ping')],
    );

    expect(generateCalls, 3); // primary + 2 alternates
    expect(fallbackCallbackCalled, isFalse);
    final failure = result.failureOrNull;
    expect(failure, isA<ApiFailure>());
    expect((failure! as ApiFailure).statusCode, 503);
    expect(failure.message.toLowerCase(), contains('high demand'));
    expect(failure.message, contains('Tried 2 alternate models'));
  });

  test(
    'testConnection succeeds via temporary 503 fallback and reports used model',
    () async {
      String? usedModel;
      final client = GeminiClient(
        overloadRetryDelay: Duration.zero,
        cachedModelsProvider: () => const <GeminiModelInfo>[
          GeminiModelInfo(id: 'gemini-flash-latest', displayName: 'Latest'),
          GeminiModelInfo(id: 'gemini-3.0-flash-lite', displayName: 'Lite'),
          GeminiModelInfo(id: 'gemini-2.5-flash', displayName: '2.5 Flash'),
        ],
        httpClient: MockClient((request) async {
          if (request.url.path ==
              '/v1beta/models/gemini-flash-latest:generateContent') {
            return http.Response(
              jsonEncode(<String, Object?>{
                'error': <String, Object?>{
                  'status': 'UNAVAILABLE',
                  'message': 'High demand',
                },
              }),
              503,
            );
          }
          return http.Response(_geminiEnvelope('{"status":"ok"}'), 200);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.testConnection(
        apiKey: 'valid-key',
        model: 'gemini-flash-latest',
        onModelUsed: (m) => usedModel = m,
      );

      expect(result.valueOrNull, isTrue);
      expect(usedModel, 'gemini-3.0-flash-lite');
    },
  );
}
