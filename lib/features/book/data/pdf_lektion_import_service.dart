import 'dart:typed_data';

import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/network/gemini_client.dart';
import '../../../core/network/gemini_models.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/secure_storage_service.dart';
import '../../../core/utils/german_article_helper.dart';
import '../../../core/utils/german_text_normalizer.dart';
import '../domain/entities/pdf_lektion_import.dart';

/// Size-aware Gemini service that extracts a single German textbook Lektion from PDF.
///
/// PDFs `<= 15 MB` are sent inline as base64 `inline_data`; larger PDFs up to
/// `50 MB` are uploaded temporarily via the resumable Gemini Files API and
/// deleted best-effort once extraction finishes.
class PdfLektionImportService {
  const PdfLektionImportService({
    required this._geminiClient,
    required this._secureStorage,
    required this._preferences,
    this.inlineThresholdBytes = GeminiClient.maxInlinePdfBytes,
    this.maxPdfBytes = GeminiClient.maxUploadPdfBytes,
    this.extractionTimeout = const Duration(seconds: 90),
  });

  final GeminiClient _geminiClient;
  final SecureStorageService _secureStorage;
  final PreferencesService _preferences;

  /// PDFs up to this byte size use inline base64 payload delivery.
  final int inlineThresholdBytes;

  /// Hard upper bound for PDF uploads accepted by the app.
  final int maxPdfBytes;

  /// Generous request timeout for PDF parsing and structured JSON extraction.
  final Duration extractionTimeout;

  static const Map<String, Object?> _lektionResponseSchema = <String, Object?>{
    'type': 'OBJECT',
    'properties': <String, Object?>{
      'number': <String, Object?>{'type': 'INTEGER'},
      'title': <String, Object?>{'type': 'STRING'},
      'grammar_topics': <String, Object?>{
        'type': 'ARRAY',
        'items': <String, Object?>{'type': 'STRING'},
      },
      'roleplay_scenario': <String, Object?>{'type': 'STRING'},
      'vocabulary': <String, Object?>{
        'type': 'ARRAY',
        'items': <String, Object?>{
          'type': 'OBJECT',
          'properties': <String, Object?>{
            'word': <String, Object?>{'type': 'STRING'},
            'article': <String, Object?>{'type': 'STRING', 'nullable': true},
            'plural': <String, Object?>{'type': 'STRING', 'nullable': true},
            'verb_forms': <String, Object?>{'type': 'STRING', 'nullable': true},
            'persian_meaning': <String, Object?>{'type': 'STRING'},
            'example_de': <String, Object?>{'type': 'STRING', 'nullable': true},
            'example_fa': <String, Object?>{'type': 'STRING', 'nullable': true},
          },
          'required': <String>['word', 'persian_meaning'],
        },
      },
    },
    'required': <String>[
      'number',
      'title',
      'grammar_topics',
      'roleplay_scenario',
      'vocabulary',
    ],
  };

  /// Extracts one Lektion from [pdfBytes] matching the `CurriculumBookPack` schema.
  Future<Result<ExtractedLektionDraft>> extractLektionFromPdf({
    required Uint8List pdfBytes,
    required String fileName,
    required int lektionNumber,
    int? startPage,
    int? endPage,
    String? topicHint,
    void Function(PdfExtractionStage stage)? onStageChanged,
  }) async {
    if (pdfBytes.isEmpty) {
      return const Err<ExtractedLektionDraft>(
        ValidationFailure(message: 'The selected PDF file is empty.'),
      );
    }
    if (pdfBytes.length > maxPdfBytes) {
      final limitMb = (maxPdfBytes / (1024 * 1024)).round();
      return Err<ExtractedLektionDraft>(
        ValidationFailure(
          message:
              'PDF exceeds the $limitMb MB limit. Please export only this Lektion or a smaller page range.',
        ),
      );
    }
    if (lektionNumber <= 0) {
      return const Err<ExtractedLektionDraft>(
        ValidationFailure(message: 'Lektion number must be positive.'),
      );
    }
    if (startPage != null && startPage < 1) {
      return const Err<ExtractedLektionDraft>(
        ValidationFailure(message: 'Start page must be 1 or greater.'),
      );
    }
    if (endPage != null && endPage < 1) {
      return const Err<ExtractedLektionDraft>(
        ValidationFailure(message: 'End page must be 1 or greater.'),
      );
    }
    if (startPage != null && endPage != null && endPage < startPage) {
      return const Err<ExtractedLektionDraft>(
        ValidationFailure(
          message: 'End page must be greater than or equal to start page.',
        ),
      );
    }

    final apiKey = await _secureStorage.readGeminiApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      return const Err<ExtractedLektionDraft>(ApiKeyMissingFailure());
    }
    final trimmedKey = apiKey.trim();

    GeminiUploadedFile? uploadedFile;
    try {
      final GeminiPart pdfPart;
      if (pdfBytes.length <= inlineThresholdBytes) {
        onStageChanged?.call(PdfExtractionStage.analyzing);
        pdfPart = GeminiInlineDataPart(
          mimeType: 'application/pdf',
          bytes: pdfBytes,
        );
      } else {
        onStageChanged?.call(PdfExtractionStage.uploading);
        final uploadResult = await _geminiClient.uploadFile(
          apiKey: trimmedKey,
          bytes: pdfBytes,
          mimeType: 'application/pdf',
          displayName: fileName.trim().isEmpty ? 'lektion.pdf' : fileName,
          timeoutOverride: extractionTimeout,
        );
        uploadedFile = uploadResult.valueOrNull;
        if (uploadedFile == null) {
          return Err<ExtractedLektionDraft>(uploadResult.failureOrNull!);
        }
        onStageChanged?.call(PdfExtractionStage.analyzing);
        pdfPart = GeminiFileDataPart(
          mimeType: uploadedFile.mimeType,
          fileUri: uploadedFile.uri,
        );
      }

      final pageInstruction = _buildPageInstruction(
        startPage: startPage,
        endPage: endPage,
      );
      final hintLine = topicHint != null && topicHint.trim().isNotEmpty
          ? 'Topic / Lektion title hint: "${topicHint.trim()}"\n'
          : '';

      final systemInstruction =
          'You are an expert German curriculum extractor for Persian-speaking learners.\n'
          'Extract ONLY Lektion $lektionNumber from the attached German textbook PDF.\n'
          '$pageInstruction$hintLine\n'
          'Output strictly a valid JSON object matching:\n'
          '{\n'
          '  "number": $lektionNumber,\n'
          '  "title": "Concise German title of this Lektion",\n'
          '  "grammar_topics": ["German rule — concise Persian note"],\n'
          '  "roleplay_scenario": "1-2 sentence A2 German speaking roleplay scenario for this Lektion",\n'
          '  "vocabulary": [\n'
          '    {\n'
          '      "word": "German lemma WITHOUT article (e.g., Bahnhof)",\n'
          '      "article": "der" | "die" | "das" | null,\n'
          '      "plural": "plural form for nouns or null",\n'
          '      "verb_forms": "Präsens · Präteritum · Perfekt for verbs or null",\n'
          '      "persian_meaning": "accurate natural Persian meaning",\n'
          '      "example_de": "short German example sentence",\n'
          '      "example_fa": "natural Persian translation"\n'
          '    }\n'
          '  ]\n'
          '}\n'
          'Rules:\n'
          '- Strictly ignore other Lektions outside the requested target/page range.\n'
          '- For nouns, ALWAYS split article into "article" (der/die/das) and keep "word" bare.\n'
          '- Extract ALL important and useful vocabulary from this Lektion: all key nouns (with der/die/das & plural), verbs (with verb_forms), adjectives, adverbs, and useful everyday expressions — typically 25–60+ words per Lektion. NEVER summarize down to just 5–10 sample words.\n'
          '- Keep example sentences concise and natural so the full vocabulary list fits cleanly inside the JSON output.\n'
          '- Do not invent unrelated chapters.';

      final response = await _geminiClient.generateStructuredJson(
        apiKey: trimmedKey,
        model: _preferences.geminiModel,
        systemInstruction: systemInstruction,
        parts: <GeminiPart>[
          pdfPart,
          GeminiTextPart(
            'Extract Lektion $lektionNumber as structured JSON now.',
          ),
        ],
        responseSchema: _lektionResponseSchema,
        temperature: 0.2,
        maxOutputTokens: 8192,
        timeoutOverride: extractionTimeout,
      );

      final json = response.valueOrNull;
      if (json == null) {
        return Err<ExtractedLektionDraft>(response.failureOrNull!);
      }
      return parseExtractedLektionJson(json, fallbackNumber: lektionNumber);
    } finally {
      if (uploadedFile != null) {
        await _geminiClient.deleteUploadedFile(
          apiKey: trimmedKey,
          fileName: uploadedFile.name,
        );
      }
    }
  }

  /// Validates and parses Gemini's structured Lektion JSON into an [ExtractedLektionDraft].
  ///
  /// Defensively accepts both `snake_case` and `camelCase` field names, strips
  /// accidental leading `der`/`die`/`das` prefixes from noun headwords, and
  /// deduplicates vocabulary entries by `(lowercase word, article)`.
  static Result<ExtractedLektionDraft> parseExtractedLektionJson(
    Map<String, dynamic> json, {
    required int fallbackNumber,
  }) {
    final title = _readString(json['title']);
    if (title == null) {
      return const Err<ExtractedLektionDraft>(
        ParseFailure(
          message: 'Gemini did not return a valid Lektion title from the PDF.',
        ),
      );
    }

    final rawNumber = json['number'];
    final number = (rawNumber is int && rawNumber > 0)
        ? rawNumber
        : fallbackNumber;

    final rawGrammar = json['grammar_topics'] ?? json['grammarTopics'];
    final grammarTopics = <String>[];
    if (rawGrammar is List) {
      final seen = <String>{};
      for (final item in rawGrammar) {
        final cleaned = _readString(item);
        if (cleaned != null && seen.add(cleaned.toLowerCase())) {
          grammarTopics.add(cleaned);
        }
      }
    }

    final roleplayScenario =
        _readString(json['roleplay_scenario'] ?? json['roleplayScenario']) ??
        '';

    final rawVocab = json['vocabulary'];
    final vocabCandidates = <ExtractedVocabCandidate>[];
    final seenVocab = <String>{};
    if (rawVocab is List) {
      for (final item in rawVocab) {
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final rawWord = _readString(item['word']);
        final meaning = _readString(
          item['persian_meaning'] ?? item['persianMeaning'],
        );
        if (rawWord == null || meaning == null) {
          continue;
        }

        final rawArticle = _readString(item['article']);
        var normalizedArticle = rawArticle == null
            ? null
            : GermanArticle.tryParse(rawArticle)?.label;
        var cleanWord = rawWord;

        // Strip accidental leading "der / die / das " from word when duplicated.
        final prefixMatch = RegExp(
          r'^(der|die|das)\s+(.+)$',
          caseSensitive: false,
        ).firstMatch(cleanWord);
        if (prefixMatch != null) {
          normalizedArticle ??= prefixMatch.group(1)?.toLowerCase();
          final stripped = prefixMatch.group(2)?.trim();
          if (stripped != null && stripped.isNotEmpty) {
            cleanWord = stripped;
          }
        }

        final dedupeKey = GermanTextNormalizer.normalize(cleanWord);
        if (dedupeKey.isEmpty || !seenVocab.add(dedupeKey)) {
          continue;
        }

        vocabCandidates.add(
          ExtractedVocabCandidate(
            word: cleanWord,
            article: normalizedArticle,
            plural: _readString(item['plural']),
            verbForms: _readString(item['verb_forms'] ?? item['verbForms']),
            persianMeaning: meaning,
            exampleDe: _readString(item['example_de'] ?? item['exampleDe']),
            exampleFa: _readString(item['example_fa'] ?? item['exampleFa']),
          ),
        );
      }
    }

    if (grammarTopics.isEmpty && vocabCandidates.isEmpty) {
      return const Err<ExtractedLektionDraft>(
        ParseFailure(
          message: 'No grammar topics or vocabulary were found. Try specifying the exact page range.',
        ),
      );
    }

    return Success<ExtractedLektionDraft>(
      ExtractedLektionDraft(
        number: number,
        title: title,
        grammarTopics: grammarTopics,
        roleplayScenario: roleplayScenario,
        vocabulary: vocabCandidates,
      ),
    );
  }

  static String _buildPageInstruction({int? startPage, int? endPage}) {
    if (startPage != null && endPage != null) {
      return 'STRICTLY analyze ONLY PDF pages $startPage through $endPage (inclusive).\n';
    }
    if (startPage != null) {
      return 'STRICTLY start analyzing from PDF page $startPage onwards.\n';
    }
    if (endPage != null) {
      return 'STRICTLY analyze ONLY PDF pages 1 through $endPage (inclusive).\n';
    }
    return 'The PDF contains this single Lektion; extract its full grammar and vocabulary.\n';
  }

  static String? _readString(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
