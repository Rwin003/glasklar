import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../error/failure.dart';
import '../error/result.dart';
import 'gemini_models.dart';

/// Injectable HTTP client for Google Gemini REST API structured JSON responses.
///
/// Always authenticates via the `x-goog-api-key` HTTP header so API keys never
/// appear in URLs, and enforces `responseMimeType: "application/json"`.
class GeminiClient {
  GeminiClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 45),
  }) : _httpClient = httpClient ?? http.Client();

  static const String _baseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';

  final http.Client _httpClient;

  /// Request timeout applied to all Gemini HTTP calls.
  final Duration timeout;

  /// Sends a multimodal prompt (text and/or native audio) expecting a JSON object.
  Future<Result<Map<String, dynamic>>> generateStructuredJson({
    required String? apiKey,
    required String model,
    required List<GeminiPart> parts,
    List<GeminiContent>? history,
    String? systemInstruction,
    Map<String, Object?>? responseSchema,
    double temperature = 0.4,
  }) async {
    final trimmedKey = apiKey?.trim();
    if (trimmedKey == null || trimmedKey.isEmpty) {
      return const Err<Map<String, dynamic>>(ApiKeyMissingFailure());
    }

    final uri = Uri.parse('$_baseUrl/$model:generateContent');
    final generationConfig = <String, Object?>{
      'responseMimeType': 'application/json',
      'temperature': temperature,
      'responseSchema': ?responseSchema,
    };

    final body = <String, Object?>{
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': <String, Object?>{
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': systemInstruction.trim()},
          ],
        },
      'contents': <Map<String, Object?>>[
        if (history != null) ...history.map((turn) => turn.toJson()),
        <String, Object?>{
          'role': 'user',
          'parts': parts.map((part) => part.toJson()).toList(),
        },
      ],
      'generationConfig': generationConfig,
    };

    http.Response response;
    try {
      response = await _httpClient
          .post(
            uri,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmedKey,
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException catch (e) {
      return Err<Map<String, dynamic>>(
        NetworkFailure(
          message: 'Gemini request timed out. Please try again.',
          cause: e,
        ),
      );
    } on SocketException catch (e) {
      return Err<Map<String, dynamic>>(
        NetworkFailure(
          message: 'No internet connection. Continuing in offline mode.',
          cause: e,
        ),
      );
    } on http.ClientException catch (e) {
      return Err<Map<String, dynamic>>(
        NetworkFailure(
          message: 'Network error while reaching Gemini API.',
          cause: e,
        ),
      );
    }

    final decodedBody = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final apiMessage = _extractErrorMessage(decodedBody);
      return Err<Map<String, dynamic>>(
        ApiFailure(
          statusCode: response.statusCode,
          message: apiMessage ?? 'Gemini returned HTTP ${response.statusCode}.',
        ),
      );
    }

    return parseStructuredResponse(decodedBody);
  }

  /// Sends a minimal structured ping to verify [apiKey] and [model] connectivity.
  Future<Result<bool>> testConnection({
    required String apiKey,
    required String model,
  }) async {
    final result = await generateStructuredJson(
      apiKey: apiKey,
      model: model,
      parts: const <GeminiPart>[
        GeminiTextPart('Respond with JSON {"status":"ok"}.'),
      ],
      temperature: 0,
    );
    return result.map((json) => json.isNotEmpty);
  }

  /// Parses the raw Gemini `generateContent` response envelope into a JSON map.
  ///
  /// Defensively strips accidental markdown code fences (````json ... ````)
  /// before decoding the inner payload.
  static Result<Map<String, dynamic>> parseStructuredResponse(String rawBody) {
    final Object? envelope;
    try {
      envelope = jsonDecode(rawBody);
    } on FormatException catch (e) {
      return Err<Map<String, dynamic>>(
        ParseFailure(message: 'Invalid JSON received from Gemini.', cause: e),
      );
    }

    if (envelope is! Map<String, dynamic>) {
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Unexpected Gemini response structure.'),
      );
    }

    final candidates = envelope['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Gemini returned no candidate responses.'),
      );
    }

    final firstCandidate = candidates.first;
    if (firstCandidate is! Map<String, dynamic>) {
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Malformed Gemini candidate payload.'),
      );
    }

    final content = firstCandidate['content'];
    if (content is! Map<String, dynamic>) {
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Missing content inside Gemini candidate.'),
      );
    }

    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) {
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Missing text parts inside Gemini candidate.'),
      );
    }

    final firstPart = parts.first;
    final rawText = firstPart is Map<String, dynamic>
        ? firstPart['text']
        : null;
    if (rawText is! String || rawText.trim().isEmpty) {
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Gemini candidate contained empty text.'),
      );
    }

    final cleaned = stripMarkdownCodeFence(rawText);
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) {
        return Success<Map<String, dynamic>>(decoded);
      }
      return const Err<Map<String, dynamic>>(
        ParseFailure(message: 'Expected a JSON object from Gemini.'),
      );
    } on FormatException catch (e) {
      return Err<Map<String, dynamic>>(
        ParseFailure(
          message: 'Could not parse structured JSON from Gemini.',
          cause: e,
        ),
      );
    }
  }

  /// Removes leading/trailing markdown fenced code blocks around a JSON payload.
  static String stripMarkdownCodeFence(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('```')) {
      return trimmed;
    }
    final lines = trimmed.split('\n');
    if (lines.length < 2) {
      return trimmed;
    }
    final contentLines = lines.skip(1).toList();
    if (contentLines.isNotEmpty && contentLines.last.trim() == '```') {
      contentLines.removeLast();
    }
    return contentLines.join('\n').trim();
  }

  String? _extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String && message.trim().isNotEmpty) {
            return message.trim();
          }
        }
      }
    } catch (_) {
      // Ignore unparseable error bodies.
    }
    return null;
  }

  /// Closes the underlying HTTP client.
  void dispose() {
    _httpClient.close();
  }
}
