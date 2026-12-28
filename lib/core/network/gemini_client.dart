import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../error/failure.dart';
import '../error/result.dart';
import 'gemini_models.dart';

/// Callback invoked when a `404` / model-mismatch triggers automatic fallback.
typedef GeminiModelFallbackCallback = Future<void> Function(
  String newModel,
  List<GeminiModelInfo> discoveredModels,
);

/// Injectable HTTP client for Google Gemini REST API structured JSON responses,
/// live model discovery, transparent `404` fallback, transient `503` overload
/// fallback, and resumable Files API upload.
///
/// Always authenticates via the `x-goog-api-key` HTTP header so API keys never
/// appear in URLs, and enforces `responseMimeType: "application/json"`.
class GeminiClient {
  GeminiClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 45),
    this.onModelFallback,
    this.cachedModelsProvider,
    this.overloadRetryDelay = const Duration(milliseconds: 500),
    this.filePollInterval = const Duration(seconds: 2),
  }) : _httpClient = httpClient ?? http.Client();

  static const String _apiRoot =
      'https://generativelanguage.googleapis.com/v1beta';
  static const String _uploadRoot =
      'https://generativelanguage.googleapis.com/upload/v1beta';

  /// Maximum PDF payload size sent inline via base64 (`15 MB`).
  static const int maxInlinePdfBytes = 15 * 1024 * 1024;

  /// Maximum PDF payload size uploaded via Gemini Files API (`50 MB`).
  static const int maxUploadPdfBytes = 50 * 1024 * 1024;

  static const List<String> _excludedModelTokens = <String>[
    'embedding',
    'embed',
    'aqa',
    'imagen',
    'veo',
    'tts',
  ];

  final http.Client _httpClient;

  /// Default request timeout applied to Gemini HTTP calls.
  final Duration timeout;

  /// Optional callback fired when automatic recovery switches to a new active model.
  final GeminiModelFallbackCallback? onModelFallback;

  /// Optional provider returning cached discovered models (e.g., from preferences).
  final List<GeminiModelInfo> Function()? cachedModelsProvider;

  /// Delay inserted between fallback attempts after a transient HTTP `503` overload.
  final Duration overloadRetryDelay;

  /// Delay between status polls while an uploaded file transitions from `PROCESSING`.
  final Duration filePollInterval;

  List<GeminiModelInfo>? _cachedAvailableModels;
  String? _cachedModelsApiKey;

  /// Normalizes a Gemini model identifier so URLs never contain `models/models/...`.
  static String normalizeModelId(String rawModel) {
    var cleaned = rawModel.trim();
    while (cleaned.startsWith('/')) {
      cleaned = cleaned.substring(1);
    }
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    while (cleaned.toLowerCase().startsWith('models/')) {
      cleaned = cleaned.substring('models/'.length).trim();
    }
    return cleaned.isEmpty ? AppConstants.defaultGeminiModel : cleaned;
  }

  /// Returns `true` for older/deprecated Flash IDs that should auto-migrate on refresh.
  static bool isDeprecatedModelId(String modelId) {
    final normalized = normalizeModelId(modelId).toLowerCase();
    return normalized.startsWith('gemini-1.0') ||
        normalized.startsWith('gemini-1.5') ||
        normalized.startsWith('gemini-2.0') ||
        normalized == 'gemini-2.5-flash';
  }

  /// Discovers active `generateContent`-capable models for [apiKey].
  Future<Result<List<GeminiModelInfo>>> listAvailableModels({
    required String? apiKey,
  }) async {
    final trimmedKey = apiKey?.trim();
    if (trimmedKey == null || trimmedKey.isEmpty) {
      return const Err<List<GeminiModelInfo>>(ApiKeyMissingFailure());
    }

    final uri = Uri.parse('$_apiRoot/models?pageSize=100');
    http.Response response;
    try {
      response = await _httpClient
          .get(uri, headers: <String, String>{'x-goog-api-key': trimmedKey})
          .timeout(timeout);
    } on TimeoutException catch (e) {
      return Err<List<GeminiModelInfo>>(
        NetworkFailure(
          message: 'Timed out while refreshing Gemini models.',
          cause: e,
        ),
      );
    } on SocketException catch (e) {
      return Err<List<GeminiModelInfo>>(
        NetworkFailure(
          message: 'No internet connection. Continuing in offline mode.',
          cause: e,
        ),
      );
    } on http.ClientException catch (e) {
      return Err<List<GeminiModelInfo>>(
        NetworkFailure(
          message: 'Network error while fetching Gemini models.',
          cause: e,
        ),
      );
    }

    final decodedBody = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final apiMessage = _extractErrorMessage(decodedBody);
      return Err<List<GeminiModelInfo>>(
        ApiFailure(
          statusCode: response.statusCode,
          message:
              apiMessage ??
              'Could not fetch models (HTTP ${response.statusCode}).',
        ),
      );
    }

    final Object? payload;
    try {
      payload = jsonDecode(decodedBody);
    } on FormatException catch (e) {
      return Err<List<GeminiModelInfo>>(
        ParseFailure(
          message: 'Invalid JSON received from Gemini models endpoint.',
          cause: e,
        ),
      );
    }

    if (payload is! Map<String, dynamic>) {
      return const Err<List<GeminiModelInfo>>(
        ParseFailure(message: 'Unexpected Gemini models response structure.'),
      );
    }

    final rawModels = payload['models'];
    if (rawModels is! List) {
      return const Err<List<GeminiModelInfo>>(
        ParseFailure(message: 'Missing models list from Gemini API.'),
      );
    }

    final seenIds = <String>{};
    final filtered = <GeminiModelInfo>[];
    for (final item in rawModels) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final rawName = item['name'];
      if (rawName is! String || rawName.trim().isEmpty) {
        continue;
      }
      final methods = item['supportedGenerationMethods'];
      if (methods is! List || !methods.contains('generateContent')) {
        continue;
      }
      final normalizedId = normalizeModelId(rawName);
      final lowerId = normalizedId.toLowerCase();
      if (_excludedModelTokens.any(lowerId.contains)) {
        continue;
      }
      if (!seenIds.add(normalizedId)) {
        continue;
      }
      final rawDisplay = (item['displayName'] as String? ?? '').trim();
      filtered.add(
        GeminiModelInfo(
          id: normalizedId,
          displayName: rawDisplay.isEmpty ? normalizedId : rawDisplay,
        ),
      );
    }

    if (filtered.isEmpty) {
      return const Err<List<GeminiModelInfo>>(
        ApiFailure(
          statusCode: 404,
          message: 'No generateContent-capable Gemini models are available for this API key.',
        ),
      );
    }

    final ranked = rankModelsForFallback(filtered);
    _cachedAvailableModels = ranked;
    _cachedModelsApiKey = trimmedKey;
    return Success<List<GeminiModelInfo>>(ranked);
  }

  /// Selects up to [maxCandidates] alternate non-specialized models for transient `503` fallback.
  ///
  /// Excludes [excludedModel] and preserves [rankModelsForFallback] priority so
  /// active Flash / Flash-Lite / `gemini-flash-latest` models are tried first.
  static List<GeminiModelInfo> pickOverloadFallbackModels({
    required List<GeminiModelInfo> models,
    required String excludedModel,
    int maxCandidates = 2,
  }) {
    final normalizedExcluded = normalizeModelId(excludedModel).toLowerCase();
    final seen = <String>{normalizedExcluded};
    final candidates = <GeminiModelInfo>[];
    for (final model in rankModelsForFallback(models)) {
      final id = normalizeModelId(model.id);
      final lowerId = id.toLowerCase();
      if (_isSpecializedModelId(lowerId) || !seen.add(lowerId)) {
        continue;
      }
      candidates.add(GeminiModelInfo(id: id, displayName: model.displayName));
      if (candidates.length >= maxCandidates) {
        break;
      }
    }
    return candidates;
  }

  static bool _isSpecializedModelId(String lowerId) {
    return lowerId.contains('image') ||
        lowerId.contains('live') ||
        lowerId.contains('audio') ||
        lowerId.contains('computer-use') ||
        lowerId.contains('robotics');
  }

  /// Selects the newest active Flash model from [models], falling back cleanly.
  static GeminiModelInfo? pickBestDefaultFlashModel(
    List<GeminiModelInfo> models,
  ) {
    if (models.isEmpty) {
      return null;
    }
    return rankModelsForFallback(models).first;
  }

  /// Returns [models] sorted with the highest-priority active Flash model first.
  ///
  /// Ranking priority (highest to lowest):
  /// 1. Stable `gemini-<v>-flash` (`v >= 3.0`, non-preview, non-exp, non-lite)
  /// 2. Exact `gemini-flash-latest`
  /// 3. Preview/exp/lite `gemini-<v>-flash*` (`v >= 3.0`, non-lite preferred)
  /// 4. Stable `gemini-<v>-flash` (`v > 1.5`, non-lite preferred)
  /// 5. Remaining `gemini-*-flash*` variants
  /// 6. `gemini-pro-latest` or other general `gemini-*` models
  /// 7. Fallback order for any remaining models
  static List<GeminiModelInfo> rankModelsForFallback(
    List<GeminiModelInfo> models,
  ) {
    final indexed = models.asMap().entries.toList();
    indexed.sort((a, b) {
      final scoreCompare = _modelRankKey(b.value.id)
          .compareTo(_modelRankKey(a.value.id));
      if (scoreCompare != 0) {
        return scoreCompare;
      }
      return a.key.compareTo(b.key);
    });
    return indexed.map((entry) => entry.value).toList();
  }

  static _ModelRankKey _modelRankKey(String rawId) {
    final id = normalizeModelId(rawId).toLowerCase();
    final isSpecialized =
        id.contains('image') ||
        id.contains('live') ||
        id.contains('audio') ||
        id.contains('computer-use') ||
        id.contains('robotics');
    final isFlash = id.contains('flash');
    final isLite = id.contains('lite');
    final isPreviewOrExp =
        id.contains('preview') || id.contains('exp') || id.contains('tuning');
    final isGemini = id.startsWith('gemini-');
    final version = _parseGeminiVersion(id);

    // Tier 6: stable gemini-3.x+ flash (non-preview, non-exp, non-lite, non-specialized)
    if (isGemini &&
        isFlash &&
        !isSpecialized &&
        !isPreviewOrExp &&
        !isLite &&
        version >= 3.0) {
      return _ModelRankKey(tier: 7, version: version, nonLiteBonus: 1);
    }
    // Tier 5: exact gemini-flash-latest
    if (id == 'gemini-flash-latest') {
      return const _ModelRankKey(tier: 6, version: 0, nonLiteBonus: 1);
    }
    // Tier 4: preview/exp/lite gemini-3.x+ flash
    if (isGemini && isFlash && !isSpecialized && version >= 3.0) {
      return _ModelRankKey(
        tier: 5,
        version: version,
        nonLiteBonus: isLite ? 0 : 1,
      );
    }
    // Tier 3: stable gemini-2.x flash (e.g., 2.5-flash, 2.0-flash)
    if (isGemini &&
        isFlash &&
        !isSpecialized &&
        !isPreviewOrExp &&
        version > 1.5) {
      return _ModelRankKey(
        tier: 4,
        version: version,
        nonLiteBonus: isLite ? 0 : 1,
      );
    }
    // Tier 2: remaining flash variants (e.g., 1.5-flash, preview 2.x flash)
    if (isGemini && isFlash && !isSpecialized) {
      return _ModelRankKey(
        tier: 3,
        version: version,
        nonLiteBonus: isLite ? 0 : 1,
      );
    }
    // Tier 1: general non-specialized Gemini models (e.g., gemini-pro-latest)
    if (isGemini && !isSpecialized) {
      final proLatestBoost = id == 'gemini-pro-latest' ? 100.0 : version;
      return _ModelRankKey(
        tier: 2,
        version: proLatestBoost,
        nonLiteBonus: isPreviewOrExp ? 0 : 1,
      );
    }
    // Tier 0: specialized or other models
    return _ModelRankKey(
      tier: isSpecialized ? 0 : 1,
      version: version,
      nonLiteBonus: 0,
    );
  }

  static double _parseGeminiVersion(String lowerId) {
    final match = RegExp(r'^gemini-(\d+)(?:\.(\d+))?(?:-|$)')
        .firstMatch(lowerId);
    if (match == null) {
      return 0.0;
    }
    final major = int.tryParse(match.group(1) ?? '0') ?? 0;
    final minor = int.tryParse(match.group(2) ?? '0') ?? 0;
    return major + (minor / 100.0);
  }

  /// Sends a multimodal prompt expecting a structured JSON object.
  ///
  /// Transparently discovers active models and retries once if [model] fails
  /// with HTTP `404` or a model-not-found / unsupported-model response (updating
  /// the saved preference via [onModelFallback]). On transient HTTP `503` /
  /// high-demand overloads, falls back to up to 2 alternate active models for
  /// this request only without overwriting the user's saved model preference.
  Future<Result<Map<String, dynamic>>> generateStructuredJson({
    required String? apiKey,
    required String model,
    required List<GeminiPart> parts,
    List<GeminiContent>? history,
    String? systemInstruction,
    Map<String, Object?>? responseSchema,
    double temperature = 0.4,
    int? maxOutputTokens,
    Duration? timeoutOverride,
    bool allowModelFallback = true,
    bool allowOverloadFallback = true,
    void Function(String usedModel)? onModelUsed,
  }) async {
    final trimmedKey = apiKey?.trim();
    if (trimmedKey == null || trimmedKey.isEmpty) {
      return const Err<Map<String, dynamic>>(ApiKeyMissingFailure());
    }

    final normalizedModel = normalizeModelId(model);
    final uri = Uri.parse('$_apiRoot/models/$normalizedModel:generateContent');
    final generationConfig = <String, Object?>{
      'responseMimeType': 'application/json',
      'temperature': temperature,
      'maxOutputTokens': ?maxOutputTokens,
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
          .timeout(timeoutOverride ?? timeout);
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
      if (allowModelFallback &&
          _isModelMismatchError(response.statusCode, apiMessage)) {
        final discovered = await listAvailableModels(apiKey: trimmedKey);
        final models = discovered.valueOrNull;
        if (models != null && models.isNotEmpty) {
          final ranked = rankModelsForFallback(models);
          final candidate = ranked
              .where((info) => info.id != normalizedModel)
              .firstOrNull;
          if (candidate != null) {
            await onModelFallback?.call(candidate.id, models);
            final retryResult = await generateStructuredJson(
              apiKey: trimmedKey,
              model: candidate.id,
              parts: parts,
              history: history,
              systemInstruction: systemInstruction,
              responseSchema: responseSchema,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              timeoutOverride: timeoutOverride,
              allowModelFallback: false,
              allowOverloadFallback: allowOverloadFallback,
              onModelUsed: onModelUsed,
            );
            if (retryResult.isSuccess) {
              return retryResult;
            }
            return Err<Map<String, dynamic>>(
              ApiFailure(
                statusCode: response.statusCode,
                message:
                    'Model "$normalizedModel" is unavailable and fallback "${candidate.id}" failed (${retryResult.failureOrNull?.message ?? 'unknown error'}). Open Settings and tap Refresh Models to select an active model.',
              ),
            );
          }
        }
        return Err<Map<String, dynamic>>(
          ApiFailure(
            statusCode: response.statusCode,
            message:
                'Model "$normalizedModel" was not found or is unsupported. Open Settings and tap Refresh Models to update.',
          ),
        );
      }

      if (allowOverloadFallback &&
          _isOverloadError(response.statusCode, decodedBody, apiMessage)) {
        final fallbackCandidates = await _resolveOverloadCandidates(
          apiKey: trimmedKey,
          excludedModel: normalizedModel,
        );
        for (final candidate in fallbackCandidates) {
          if (overloadRetryDelay > Duration.zero) {
            await Future<void>.delayed(overloadRetryDelay);
          }
          final retryResult = await generateStructuredJson(
            apiKey: trimmedKey,
            model: candidate.id,
            parts: parts,
            history: history,
            systemInstruction: systemInstruction,
            responseSchema: responseSchema,
            temperature: temperature,
            maxOutputTokens: maxOutputTokens,
            timeoutOverride: timeoutOverride,
            allowModelFallback: false,
            allowOverloadFallback: false,
          );
          if (retryResult.isSuccess) {
            onModelUsed?.call(candidate.id);
            return retryResult;
          }
          final retryFailure = retryResult.failureOrNull;
          if (retryFailure is ApiFailure &&
              (retryFailure.statusCode == 401 ||
                  retryFailure.statusCode == 403)) {
            return retryResult;
          }
        }
        final baseMessage =
            apiMessage ??
            'Gemini is currently experiencing high demand (HTTP ${response.statusCode}).';
        return Err<Map<String, dynamic>>(
          ApiFailure(
            statusCode: 503,
            message: fallbackCandidates.isEmpty
                ? baseMessage
                : '$baseMessage Tried ${fallbackCandidates.length} alternate model${fallbackCandidates.length == 1 ? '' : 's'} without success. Please try again shortly.',
          ),
        );
      }

      return Err<Map<String, dynamic>>(
        ApiFailure(
          statusCode: response.statusCode,
          message: apiMessage ?? 'Gemini returned HTTP ${response.statusCode}.',
        ),
      );
    }

    final parsed = parseStructuredResponse(decodedBody);
    if (parsed.isSuccess) {
      onModelUsed?.call(normalizedModel);
    }
    return parsed;
  }

  /// Sends a minimal structured ping to verify [apiKey] and [model] connectivity.
  Future<Result<bool>> testConnection({
    required String apiKey,
    required String model,
    void Function(String usedModel)? onModelUsed,
  }) async {
    final result = await generateStructuredJson(
      apiKey: apiKey,
      model: model,
      parts: const <GeminiPart>[
        GeminiTextPart('Respond with JSON {"status":"ok"}.'),
      ],
      temperature: 0,
      onModelUsed: onModelUsed,
    );
    return result.map((json) => json.isNotEmpty);
  }

  Future<List<GeminiModelInfo>> _resolveOverloadCandidates({
    required String apiKey,
    required String excludedModel,
  }) async {
    List<GeminiModelInfo> pool = const <GeminiModelInfo>[];
    if (_cachedModelsApiKey == apiKey &&
        _cachedAvailableModels != null &&
        _cachedAvailableModels!.isNotEmpty) {
      pool = _cachedAvailableModels!;
    } else {
      final provided = cachedModelsProvider?.call();
      if (provided != null && provided.isNotEmpty) {
        pool = provided;
      }
    }

    var candidates = pickOverloadFallbackModels(
      models: pool,
      excludedModel: excludedModel,
      maxCandidates: 2,
    );

    if (candidates.length < 2) {
      final refreshed = await listAvailableModels(apiKey: apiKey);
      final refreshedModels = refreshed.valueOrNull;
      if (refreshedModels != null && refreshedModels.isNotEmpty) {
        candidates = pickOverloadFallbackModels(
          models: refreshedModels,
          excludedModel: excludedModel,
          maxCandidates: 2,
        );
      }
    }
    return candidates;
  }

  /// Uploads a large file (e.g., PDF > 15 MB) using the resumable Gemini Files API.
  Future<Result<GeminiUploadedFile>> uploadFile({
    required String apiKey,
    required Uint8List bytes,
    required String mimeType,
    required String displayName,
    Duration? timeoutOverride,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      return const Err<GeminiUploadedFile>(ApiKeyMissingFailure());
    }
    final effectiveTimeout = timeoutOverride ?? const Duration(seconds: 90);

    try {
      final startUri = Uri.parse('$_uploadRoot/files');
      final startResponse = await _httpClient
          .post(
            startUri,
            headers: <String, String>{
              'x-goog-api-key': trimmedKey,
              'X-Goog-Upload-Protocol': 'resumable',
              'X-Goog-Upload-Command': 'start',
              'X-Goog-Upload-Header-Content-Length': bytes.length.toString(),
              'X-Goog-Upload-Header-Content-Type': mimeType,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'file': <String, Object?>{'display_name': displayName},
            }),
          )
          .timeout(effectiveTimeout);

      if (startResponse.statusCode < 200 || startResponse.statusCode >= 300) {
        final message = _extractErrorMessage(
          utf8.decode(startResponse.bodyBytes, allowMalformed: true),
        );
        return Err<GeminiUploadedFile>(
          ApiFailure(
            statusCode: startResponse.statusCode,
            message:
                message ??
                'Failed to start PDF upload (HTTP ${startResponse.statusCode}).',
          ),
        );
      }

      String? uploadUrl;
      startResponse.headers.forEach((key, value) {
        if (key.toLowerCase() == 'x-goog-upload-url') {
          uploadUrl = value;
        }
      });
      if (uploadUrl == null || uploadUrl!.trim().isEmpty) {
        return const Err<GeminiUploadedFile>(
          ParseFailure(
            message: 'Gemini Files API did not return an upload URL.',
          ),
        );
      }

      final uploadResponse = await _httpClient
          .post(
            Uri.parse(uploadUrl!.trim()),
            headers: <String, String>{
              'Content-Length': bytes.length.toString(),
              'X-Goog-Upload-Offset': '0',
              'X-Goog-Upload-Command': 'upload, finalize',
              'Content-Type': mimeType,
            },
            body: bytes,
          )
          .timeout(effectiveTimeout);

      final uploadBody = utf8.decode(
        uploadResponse.bodyBytes,
        allowMalformed: true,
      );
      if (uploadResponse.statusCode < 200 || uploadResponse.statusCode >= 300) {
        final message = _extractErrorMessage(uploadBody);
        return Err<GeminiUploadedFile>(
          ApiFailure(
            statusCode: uploadResponse.statusCode,
            message:
                message ??
                'Failed to upload PDF (HTTP ${uploadResponse.statusCode}).',
          ),
        );
      }

      final parsed = _parseFilePayload(uploadBody, fallbackMimeType: mimeType);
      if (parsed == null) {
        return const Err<GeminiUploadedFile>(
          ParseFailure(
            message: 'Malformed file metadata returned by Gemini Files API.',
          ),
        );
      }

      var current = parsed;
      var attempts = 0;
      while (current.state == 'PROCESSING' && attempts < 5) {
        attempts++;
        await Future<void>.delayed(filePollInterval);
        final pollName = current.file.name.startsWith('/')
            ? current.file.name.substring(1)
            : current.file.name;
        final pollResponse = await _httpClient
            .get(
              Uri.parse('$_apiRoot/$pollName'),
              headers: <String, String>{'x-goog-api-key': trimmedKey},
            )
            .timeout(timeout);
        if (pollResponse.statusCode >= 200 && pollResponse.statusCode < 300) {
          final polled = _parseFilePayload(
            utf8.decode(pollResponse.bodyBytes, allowMalformed: true),
            fallbackMimeType: mimeType,
          );
          if (polled != null) {
            current = polled;
          }
        }
      }

      if (current.state == 'FAILED') {
        unawaited(
          deleteUploadedFile(apiKey: trimmedKey, fileName: current.file.name),
        );
        return const Err<GeminiUploadedFile>(
          ApiFailure(
            statusCode: 500,
            message: 'Gemini failed to process the uploaded PDF file.',
          ),
        );
      }

      return Success<GeminiUploadedFile>(current.file);
    } on TimeoutException catch (e) {
      return Err<GeminiUploadedFile>(
        NetworkFailure(
          message: 'PDF upload timed out. Please try a smaller page range.',
          cause: e,
        ),
      );
    } on SocketException catch (e) {
      return Err<GeminiUploadedFile>(
        NetworkFailure(
          message: 'No internet connection. Cannot upload PDF.',
          cause: e,
        ),
      );
    } on http.ClientException catch (e) {
      return Err<GeminiUploadedFile>(
        NetworkFailure(
          message: 'Network error while uploading PDF to Gemini.',
          cause: e,
        ),
      );
    }
  }

  /// Best-effort deletion of a temporary file uploaded to the Gemini Files API.
  Future<void> deleteUploadedFile({
    required String apiKey,
    required String fileName,
  }) async {
    final trimmedKey = apiKey.trim();
    var normalizedName = fileName.trim();
    while (normalizedName.startsWith('/')) {
      normalizedName = normalizedName.substring(1);
    }
    if (trimmedKey.isEmpty || normalizedName.isEmpty) {
      return;
    }
    try {
      await _httpClient
          .delete(
            Uri.parse('$_apiRoot/$normalizedName'),
            headers: <String, String>{'x-goog-api-key': trimmedKey},
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Best-effort cleanup; never mask the extraction outcome.
    }
  }

  static bool _isModelMismatchError(int statusCode, String? apiMessage) {
    if (statusCode == 404) {
      return true;
    }
    if (statusCode == 400 && apiMessage != null) {
      final lower = apiMessage.toLowerCase();
      return lower.contains('not found') ||
          lower.contains('not supported') ||
          lower.contains('deprecated') ||
          lower.contains('unknown model') ||
          lower.contains('invalid model');
    }
    return false;
  }

  static bool _isOverloadError(
    int statusCode,
    String rawBody,
    String? apiMessage,
  ) {
    if (statusCode == 503) {
      return true;
    }
    final combined = '${apiMessage ?? ''} $rawBody'.toLowerCase();
    return combined.contains('unavailable') ||
        combined.contains('high demand') ||
        combined.contains('overloaded');
  }

  static _ParsedUploadedFile? _parseFilePayload(
    String rawBody, {
    required String fallbackMimeType,
  }) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final fileMap = decoded['file'] is Map<String, dynamic>
          ? decoded['file'] as Map<String, dynamic>
          : decoded;
      final name = (fileMap['name'] as String? ?? '').trim();
      final uri = (fileMap['uri'] as String? ?? '').trim();
      if (name.isEmpty || uri.isEmpty) {
        return null;
      }
      final mime = (fileMap['mimeType'] as String? ?? '').trim();
      final state = (fileMap['state'] as String? ?? 'ACTIVE').trim();
      return _ParsedUploadedFile(
        file: GeminiUploadedFile(
          name: name,
          uri: uri,
          mimeType: mime.isEmpty ? fallbackMimeType : mime,
        ),
        state: state.toUpperCase(),
      );
    } catch (_) {
      return null;
    }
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

class _ModelRankKey implements Comparable<_ModelRankKey> {
  const _ModelRankKey({
    required this.tier,
    required this.version,
    required this.nonLiteBonus,
  });

  final int tier;
  final double version;
  final int nonLiteBonus;

  @override
  int compareTo(_ModelRankKey other) {
    final tierCmp = tier.compareTo(other.tier);
    if (tierCmp != 0) {
      return tierCmp;
    }
    final versionCmp = version.compareTo(other.version);
    if (versionCmp != 0) {
      return versionCmp;
    }
    return nonLiteBonus.compareTo(other.nonLiteBonus);
  }
}

class _ParsedUploadedFile {
  const _ParsedUploadedFile({required this.file, required this.state});

  final GeminiUploadedFile file;
  final String state;
}
