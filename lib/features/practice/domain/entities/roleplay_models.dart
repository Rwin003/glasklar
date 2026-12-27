/// Speaking scenario presented in the AI Voice Roleplay picker.
class RoleplayScenario {
  const RoleplayScenario({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.promptDe,
    this.isFromCurrentLektion = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final String promptDe;
  final bool isFromCurrentLektion;

  /// Curated everyday A1/A2 German scenarios available alongside the active Lektion.
  static const List<RoleplayScenario> everydayScenarios = <RoleplayScenario>[
    RoleplayScenario(
      id: 'cafe',
      title: 'Im Café',
      subtitle: 'Order drinks, ask about ingredients & pay politely',
      promptDe: 'Du bist Kellner/in in einem gemütlichen Café in Berlin. Begrüße den Gast freundlich und frage nach seiner Bestellung.',
    ),
    RoleplayScenario(
      id: 'doctor',
      title: 'Beim Arzt',
      subtitle: 'Describe symptoms, ask questions & understand advice',
      promptDe: 'Du bist Hausarzt/Hausärztin in einer Praxis. Begrüße den Patienten und frage nach seinen Beschwerden.',
    ),
    RoleplayScenario(
      id: 'university',
      title: 'An der Universität',
      subtitle: 'Introduce yourself, discuss courses & plan group work',
      promptDe: 'Du bist Kommilitone/Kommilitonin in der Bibliothek. Begrüße deinen Gesprächspartner und sprich über das Studium.',
    ),
    RoleplayScenario(
      id: 'apartment',
      title: 'Wohnungssuche',
      subtitle: 'Call a landlord about rent, rooms & viewing time',
      promptDe: 'Du bist Vermieter/in einer hellen Zwei-Zimmer-Wohnung. Begrüße den Interessenten und beantworte Fragen zur Wohnung.',
    ),
  ];
}

/// Key vocabulary suggestion returned by Gemini during Roleplay or Exams.
class SuggestedVocab {
  const SuggestedVocab({
    required this.word,
    required this.persianMeaning,
    this.article,
    this.plural,
    this.verbForms,
    this.exampleDe,
    this.exampleFa,
  });

  final String word;
  final String? article;
  final String? plural;
  final String? verbForms;
  final String persianMeaning;
  final String? exampleDe;
  final String? exampleFa;

  String get displayGerman =>
      article == null || article!.isEmpty ? word : '$article $word';
}

/// Grammar or phrasing weakness detected during AI evaluation.
class DetectedWeakness {
  const DetectedWeakness({required this.tag, required this.descriptionFa});

  /// Short normalized tag such as `weil-satz`, `dativ-praepositionen`, `perfekt`.
  final String tag;

  /// Concise Persian explanation/tip displayed in the Weakness Tracker.
  final String descriptionFa;
}

/// Structured response returned by Gemini for a single Roleplay turn.
class RoleplayTurnResponse {
  const RoleplayTurnResponse({
    required this.replyDe,
    required this.replyFaHint,
    required this.userTranscript,
    required this.correctedDe,
    required this.feedbackFa,
    required this.suggestedVocab,
    required this.detectedWeaknesses,
  });

  final String replyDe;
  final String? replyFaHint;
  final String? userTranscript;
  final String? correctedDe;
  final String? feedbackFa;
  final List<SuggestedVocab> suggestedVocab;
  final List<DetectedWeakness> detectedWeaknesses;
}

/// Chat message rendered inside the AI Voice Roleplay screen.
class RoleplayMessage {
  const RoleplayMessage({
    required this.id,
    required this.isUser,
    required this.textDe,
    required this.timestamp,
    this.hintFa,
    this.correctedDe,
    this.feedbackFa,
    this.suggestedVocab = const <SuggestedVocab>[],
  });

  final String id;
  final bool isUser;
  final String textDe;
  final DateTime timestamp;
  final String? hintFa;
  final String? correctedDe;
  final String? feedbackFa;
  final List<SuggestedVocab> suggestedVocab;

  bool get hasFeedback =>
      (correctedDe != null && correctedDe!.isNotEmpty) ||
      (feedbackFa != null && feedbackFa!.isNotEmpty) ||
      suggestedVocab.isNotEmpty;

  RoleplayMessage copyWith({
    String? textDe,
    String? correctedDe,
    String? feedbackFa,
    List<SuggestedVocab>? suggestedVocab,
  }) {
    return RoleplayMessage(
      id: id,
      isUser: isUser,
      textDe: textDe ?? this.textDe,
      timestamp: timestamp,
      hintFa: hintFa,
      correctedDe: correctedDe ?? this.correctedDe,
      feedbackFa: feedbackFa ?? this.feedbackFa,
      suggestedVocab: suggestedVocab ?? this.suggestedVocab,
    );
  }
}
