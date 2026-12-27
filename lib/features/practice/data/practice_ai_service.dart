import '../../../core/error/failure.dart';
import '../../../core/error/result.dart';
import '../../../core/network/gemini_client.dart';
import '../../../core/network/gemini_models.dart';
import '../../../core/services/audio_recorder_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/secure_storage_service.dart';
import '../../../core/utils/german_article_helper.dart';
import '../../book/domain/entities/book_entities.dart';
import '../domain/entities/roleplay_models.dart';
import '../domain/entities/weekly_exam_models.dart';
import '../domain/services/exam_scoring_service.dart';

/// Gemini-powered structured AI coach for Roleplay and 4-skill Mini-Goethe Exams.
class PracticeAiService {
  const PracticeAiService({
    required this._geminiClient,
    required this._secureStorage,
    required this._preferences,
  });

  final GeminiClient _geminiClient;
  final SecureStorageService _secureStorage;
  final PreferencesService _preferences;

  /// Sends a single text or native-audio Roleplay turn to Gemini Flash.
  Future<Result<RoleplayTurnResponse>> sendRoleplayTurn({
    required RoleplayScenario scenario,
    required StudyCurriculumContext curriculum,
    required List<RoleplayMessage> history,
    String? userText,
    RecordedAudio? userAudio,
  }) async {
    final apiKey = await _secureStorage.readGeminiApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const Err<RoleplayTurnResponse>(ApiKeyMissingFailure());
    }

    final systemInstruction =
        'You are a friendly German speaking partner for a Persian-speaking learner.\n'
        'Scenario: ${scenario.title} — ${scenario.promptDe}\n'
        'Learner Curriculum Context (strictly tailor grammar and vocabulary up to Current Lektion):\n'
        '${curriculum.toPromptSummary()}\n\n'
        'Respond strictly in JSON matching:\n'
        '{\n'
        '  "reply_de": "Natural A2 German reply (1-3 sentences)",\n'
        '  "reply_fa_hint": "Brief Persian hint summarizing your reply",\n'
        '  "user_transcript": "Accurate German transcript if audio was sent, else null",\n'
        '  "corrected_de": "Corrected version of the learner message (null if already natural)",\n'
        '  "feedback_fa": "Short encouraging Persian grammar/wording note",\n'
        '  "suggested_vocab": [{"word":"...","article":"der|die|das|null","plural":"...","verb_forms":"...","persian_meaning":"...","example_de":"...","example_fa":"..."}],\n'
        '  "detected_weaknesses": [{"tag":"short-slug","description_fa":"concise Persian tip"}]\n'
        '}';

    final geminiHistory = history
        .map(
          (msg) => GeminiContent(
            role: msg.isUser ? 'user' : 'model',
            parts: <GeminiPart>[GeminiTextPart(msg.textDe)],
          ),
        )
        .toList();

    final parts = <GeminiPart>[
      if (userAudio != null) ...<GeminiPart>[
        const GeminiTextPart(
          'Transcribe the learner audio accurately in "user_transcript", reply naturally in role, and give concise Persian feedback.',
        ),
        GeminiAudioPart(mimeType: userAudio.mimeType, bytes: userAudio.bytes),
      ] else
        GeminiTextPart(userText?.trim() ?? 'Hallo!'),
    ];

    final response = await _geminiClient.generateStructuredJson(
      apiKey: apiKey,
      model: _preferences.geminiModel,
      systemInstruction: systemInstruction,
      history: geminiHistory,
      parts: parts,
      temperature: 0.55,
    );

    final json = response.valueOrNull;
    if (json == null) {
      return Err<RoleplayTurnResponse>(response.failureOrNull!);
    }
    return parseRoleplayResponse(json);
  }

  /// Generates a 4-skill Mini-Goethe exam prioritized by curriculum & weaknesses.
  Future<Result<ExamBlueprint>> generateWeeklyExam({
    required StudyCurriculumContext curriculum,
    required List<WeaknessRecord> topWeaknesses,
  }) async {
    final apiKey = await _secureStorage.readGeminiApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const Err<ExamBlueprint>(ApiKeyMissingFailure());
    }

    final weaknessBlock = topWeaknesses.isEmpty
        ? 'No logged weaknesses yet.'
        : topWeaknesses
              .take(5)
              .map(
                (w) => '- ${w.tag} (${w.occurrenceCount}x): ${w.descriptionFa}',
              )
              .join('\n');

    final systemInstruction =
        'You are a Goethe-Institut A2 examiner creating a concise Mini-Goethe 4-skill exam.\n'
        'Learner Curriculum Context:\n${curriculum.toPromptSummary()}\n\n'
        'Prioritize testing these recurring learner weaknesses:\n$weaknessBlock\n\n'
        'Return strictly valid JSON with:\n'
        '{\n'
        '  "lesen_passage_de": "Short 80-120 word German reading text",\n'
        '  "lesen_questions": [{"prompt_de":"...","options":["...","...","..."],"correct_index":0,"explanation_fa":"..."}],\n'
        '  "hoeren_script_de": "Short 70-110 word German listening dialogue/announcement",\n'
        '  "hoeren_questions": [{"prompt_de":"...","options":["...","...","..."],"correct_index":1,"explanation_fa":"..."}],\n'
        '  "schreiben_prompt_de": "Short email/paragraph writing task",\n'
        '  "schreiben_bullets": ["Point 1","Point 2","Point 3"],\n'
        '  "sprechen_prompt_de": "30-60 second German speaking prompt",\n'
        '  "sprechen_bullets": ["Point 1","Point 2","Point 3"]\n'
        '}\nInclude 3 or 4 questions each for lesen_questions and hoeren_questions.';

    final response = await _geminiClient.generateStructuredJson(
      apiKey: apiKey,
      model: _preferences.geminiModel,
      systemInstruction: systemInstruction,
      parts: const <GeminiPart>[
        GeminiTextPart('Generate a fresh Mini-Goethe weekly exam now.'),
      ],
      temperature: 0.6,
    );

    final json = response.valueOrNull;
    if (json == null) {
      return Err<ExamBlueprint>(response.failureOrNull!);
    }
    return parseExamBlueprint(json);
  }

  /// Grades the learner's Schreiben response and extracts weaknesses & vocab.
  Future<Result<SkillEvaluation>> gradeSchreiben({
    required StudyCurriculumContext curriculum,
    required String promptDe,
    required String userEssay,
  }) async {
    final apiKey = await _secureStorage.readGeminiApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const Err<SkillEvaluation>(ApiKeyMissingFailure());
    }

    final systemInstruction =
        'You are a fair Goethe A2 writing examiner for a Persian-speaking learner.\n'
        'Curriculum Context:\n${curriculum.toPromptSummary()}\n\n'
        'Evaluate task fulfillment, grammar, and vocabulary. Return strictly JSON:\n'
        '{\n'
        '  "score": 0,\n'
        '  "corrected_de": "Corrected version of the learner text",\n'
        '  "feedback_fa": "Clear constructive Persian feedback",\n'
        '  "weaknesses": [{"tag":"short-slug","description_fa":"concise Persian tip"}],\n'
        '  "missed_vocab": [{"word":"...","article":"der|die|das|null","plural":"...","verb_forms":"...","persian_meaning":"...","example_de":"...","example_fa":"..."}]\n'
        '}';

    final response = await _geminiClient.generateStructuredJson(
      apiKey: apiKey,
      model: _preferences.geminiModel,
      systemInstruction: systemInstruction,
      parts: <GeminiPart>[
        GeminiTextPart('Prompt:\n$promptDe\n\nLearner Answer:\n$userEssay'),
      ],
      temperature: 0.25,
    );

    final json = response.valueOrNull;
    if (json == null) {
      return Err<SkillEvaluation>(response.failureOrNull!);
    }
    return parseSkillEvaluation(json);
  }

  /// Grades a 30–60s native audio clip (or optional text fallback) for Sprechen.
  Future<Result<SkillEvaluation>> gradeSprechen({
    required StudyCurriculumContext curriculum,
    required String promptDe,
    RecordedAudio? audio,
    String? textFallback,
  }) async {
    final apiKey = await _secureStorage.readGeminiApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const Err<SkillEvaluation>(ApiKeyMissingFailure());
    }

    final systemInstruction =
        'You are a fair Goethe A2 speaking examiner for a Persian-speaking learner.\n'
        'Curriculum Context:\n${curriculum.toPromptSummary()}\n\n'
        'Evaluate pronunciation, fluency, grammar, and vocabulary. Return strictly JSON:\n'
        '{\n'
        '  "score": 0,\n'
        '  "transcript": "Verbatim German transcript of what was spoken",\n'
        '  "corrected_de": "Improved natural A2 German version",\n'
        '  "feedback_fa": "Clear Persian feedback on pronunciation, grammar & vocab",\n'
        '  "weaknesses": [{"tag":"short-slug","description_fa":"concise Persian tip"}],\n'
        '  "missed_vocab": [{"word":"...","article":"der|die|das|null","plural":"...","verb_forms":"...","persian_meaning":"...","example_de":"...","example_fa":"..."}]\n'
        '}';

    final parts = <GeminiPart>[
      if (audio != null) ...<GeminiPart>[
        GeminiTextPart('Speaking Prompt:\n$promptDe\nEvaluate the audio.'),
        GeminiAudioPart(mimeType: audio.mimeType, bytes: audio.bytes),
      ] else
        GeminiTextPart(
          'Speaking Prompt:\n$promptDe\n\nLearner Response (text fallback):\n${textFallback ?? ''}',
        ),
    ];

    final response = await _geminiClient.generateStructuredJson(
      apiKey: apiKey,
      model: _preferences.geminiModel,
      systemInstruction: systemInstruction,
      parts: parts,
      temperature: 0.25,
    );

    final json = response.valueOrNull;
    if (json == null) {
      return Err<SkillEvaluation>(response.failureOrNull!);
    }
    return parseSkillEvaluation(json);
  }

  /// Parses a structured Gemini Roleplay JSON map into [RoleplayTurnResponse].
  static Result<RoleplayTurnResponse> parseRoleplayResponse(
    Map<String, dynamic> json,
  ) {
    final replyDe = _readString(json['reply_de']);
    if (replyDe == null) {
      return const Err<RoleplayTurnResponse>(
        ParseFailure(message: 'Gemini roleplay response missed "reply_de".'),
      );
    }
    return Success<RoleplayTurnResponse>(
      RoleplayTurnResponse(
        replyDe: replyDe,
        replyFaHint: _readString(json['reply_fa_hint']),
        userTranscript: _readString(json['user_transcript']),
        correctedDe: _readString(json['corrected_de']),
        feedbackFa: _readString(json['feedback_fa']),
        suggestedVocab: _parseVocabList(json['suggested_vocab']),
        detectedWeaknesses: _parseWeaknessList(json['detected_weaknesses']),
      ),
    );
  }

  /// Parses a structured Gemini Weekly Exam JSON map into [ExamBlueprint].
  static Result<ExamBlueprint> parseExamBlueprint(Map<String, dynamic> json) {
    final lesenPassage = _readString(json['lesen_passage_de']);
    final hoerenScript = _readString(json['hoeren_script_de']);
    final schreibenPrompt = _readString(json['schreiben_prompt_de']);
    final sprechenPrompt = _readString(json['sprechen_prompt_de']);

    final lesenQuestions = _parseQuestions(json['lesen_questions'], 'lesen');
    final hoerenQuestions = _parseQuestions(json['hoeren_questions'], 'hoeren');

    if (lesenPassage == null ||
        hoerenScript == null ||
        schreibenPrompt == null ||
        sprechenPrompt == null ||
        lesenQuestions.isEmpty ||
        hoerenQuestions.isEmpty) {
      return const Err<ExamBlueprint>(
        ParseFailure(
          message: 'Generated exam JSON was missing required sections.',
        ),
      );
    }

    return Success<ExamBlueprint>(
      ExamBlueprint(
        lesenPassageDe: lesenPassage,
        lesenQuestions: lesenQuestions,
        hoerenScriptDe: hoerenScript,
        hoerenQuestions: hoerenQuestions,
        schreibenPromptDe: schreibenPrompt,
        schreibenBullets: _parseStringList(json['schreiben_bullets']),
        sprechenPromptDe: sprechenPrompt,
        sprechenBullets: _parseStringList(json['sprechen_bullets']),
      ),
    );
  }

  /// Parses a structured Gemini Schreiben/Sprechen grading JSON map.
  static Result<SkillEvaluation> parseSkillEvaluation(
    Map<String, dynamic> json,
  ) {
    final rawScore = json['score'];
    final score = rawScore is num ? ExamScoringService.clampScore(rawScore) : 0;
    final feedback = _readString(json['feedback_fa']);
    if (feedback == null) {
      return const Err<SkillEvaluation>(
        ParseFailure(message: 'Evaluation response missed "feedback_fa".'),
      );
    }

    return Success<SkillEvaluation>(
      SkillEvaluation(
        score: score,
        correctedDe: _readString(json['corrected_de']),
        transcriptDe: _readString(json['transcript']),
        feedbackFa: feedback,
        weaknesses: _parseWeaknessList(json['weaknesses']),
        missedVocab: _parseVocabList(json['missed_vocab']),
      ),
    );
  }

  static List<ExamQuestion> _parseQuestions(Object? raw, String prefix) {
    if (raw is! List) {
      return const <ExamQuestion>[];
    }
    final questions = <ExamQuestion>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final prompt = _readString(item['prompt_de']);
      final options = _parseStringList(item['options']);
      final rawIndex = item['correct_index'];
      if (prompt == null || options.length < 2) {
        continue;
      }
      final correctIndex = rawIndex is int
          ? rawIndex.clamp(0, options.length - 1)
          : 0;
      questions.add(
        ExamQuestion(
          id: '${prefix}_$i',
          promptDe: prompt,
          options: options,
          correctIndex: correctIndex,
          explanationFa: _readString(item['explanation_fa']),
        ),
      );
    }
    return questions;
  }

  static List<SuggestedVocab> _parseVocabList(Object? raw) {
    if (raw is! List) {
      return const <SuggestedVocab>[];
    }
    final items = <SuggestedVocab>[];
    for (final entry in raw) {
      if (entry is! Map<String, dynamic>) {
        continue;
      }
      final word = _readString(entry['word']);
      final meaning = _readString(entry['persian_meaning']);
      if (word == null || meaning == null) {
        continue;
      }
      final rawArticle = _readString(entry['article']);
      items.add(
        SuggestedVocab(
          word: word,
          article: rawArticle == null
              ? null
              : GermanArticle.tryParse(rawArticle)?.label,
          plural: _readString(entry['plural']),
          verbForms: _readString(entry['verb_forms']),
          persianMeaning: meaning,
          exampleDe: _readString(entry['example_de']),
          exampleFa: _readString(entry['example_fa']),
        ),
      );
    }
    return items;
  }

  static List<DetectedWeakness> _parseWeaknessList(Object? raw) {
    if (raw is! List) {
      return const <DetectedWeakness>[];
    }
    final items = <DetectedWeakness>[];
    for (final entry in raw) {
      if (entry is! Map<String, dynamic>) {
        continue;
      }
      final tag = _readString(entry['tag']);
      final description = _readString(entry['description_fa']);
      if (tag == null || description == null) {
        continue;
      }
      items.add(DetectedWeakness(tag: tag, descriptionFa: description));
    }
    return items;
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) {
      return const <String>[];
    }
    return raw
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  static String? _readString(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
