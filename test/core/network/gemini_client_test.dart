import 'dart:convert';
import 'dart:typed_data';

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
      model: 'gemini-2.5-flash',
      parts: const <GeminiPart>[GeminiTextPart('hello')],
    );

    expect(result.failureOrNull, isA<ApiKeyMissingFailure>());
  });

  test('sends x-goog-api-key header, JSON config, and base64 audio', () async {
    late http.Request capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        _geminiEnvelope('{"reply_de":"Sehr gut!","score":92}'),
        200,
      );
    });
    final client = GeminiClient(httpClient: mockClient);
    addTearDown(client.dispose);

    final audioBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
    final result = await client.generateStructuredJson(
      apiKey: 'test-secret-key',
      model: 'gemini-2.5-flash',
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
    expect(capturedRequest.url.toString(), contains('gemini-2.5-flash'));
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
        model: 'gemini-2.5-flash',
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
      model: 'gemini-2.5-flash',
    );
    expect(result.valueOrNull, isTrue);
  });
}
