import 'roleplay_models.dart';

/// Multiple-choice or True/False comprehension question used in Lesen & Hören.
class ExamQuestion {
  const ExamQuestion({
    required this.id,
    required this.promptDe,
    required this.options,
    required this.correctIndex,
    this.explanationFa,
  });

  final String id;
  final String promptDe;
  final List<String> options;
  final int correctIndex;
  final String? explanationFa;
}

/// Complete 4-skill Mini-Goethe exam generated dynamically by Gemini.
class ExamBlueprint {
  const ExamBlueprint({
    required this.lesenPassageDe,
    required this.lesenQuestions,
    required this.hoerenScriptDe,
    required this.hoerenQuestions,
    required this.schreibenPromptDe,
    required this.schreibenBullets,
    required this.sprechenPromptDe,
    required this.sprechenBullets,
  });

  final String lesenPassageDe;
  final List<ExamQuestion> lesenQuestions;
  final String hoerenScriptDe;
  final List<ExamQuestion> hoerenQuestions;
  final String schreibenPromptDe;
  final List<String> schreibenBullets;
  final String sprechenPromptDe;
  final List<String> sprechenBullets;
}

/// AI-graded outcome for Schreiben or Sprechen.
class SkillEvaluation {
  const SkillEvaluation({
    required this.score,
    required this.feedbackFa,
    this.correctedDe,
    this.transcriptDe,
    this.weaknesses = const <DetectedWeakness>[],
    this.missedVocab = const <SuggestedVocab>[],
  });

  /// Normalized score from `0` to `100`.
  final int score;
  final String? correctedDe;
  final String? transcriptDe;
  final String feedbackFa;
  final List<DetectedWeakness> weaknesses;
  final List<SuggestedVocab> missedVocab;
}

/// Persisted summary record stored in SQLite `weekly_exams`.
class WeeklyExamRecord {
  const WeeklyExamRecord({
    required this.date,
    required this.upToLektion,
    required this.lesenScore,
    required this.hoerenScore,
    required this.schreibenScore,
    required this.sprechenScore,
    required this.detailsJson,
    this.id,
  });

  final int? id;
  final String date;
  final int upToLektion;
  final int lesenScore;
  final int hoerenScore;
  final int schreibenScore;
  final int sprechenScore;
  final String detailsJson;

  /// Mean score across all four Goethe skills (`0..100`).
  double get averageScore =>
      (lesenScore + hoerenScore + schreibenScore + sprechenScore) / 4.0;
}

/// Recurring learner mistake tracked inside SQLite `weaknesses`.
class WeaknessRecord {
  const WeaknessRecord({
    required this.id,
    required this.tag,
    required this.descriptionFa,
    required this.occurrenceCount,
    required this.lastSeen,
  });

  final int id;
  final String tag;
  final String descriptionFa;
  final int occurrenceCount;
  final String lastSeen;
}
