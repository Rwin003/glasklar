/// Application-wide immutable constants for Glasklar.
abstract final class AppConstants {
  /// Display name of the application.
  static const String appName = 'Glasklar';

  /// Default SQLite database filename (kept stable across app upgrades).
  static const String databaseName = 'deutschflow.db';

  /// Current SQLite schema version.
  static const int databaseVersion = 6;

  /// Bundled JSON curriculum packs seeded idempotently on startup/migration.
  static const List<String> bundledCurriculumAssets = <String>[
    'assets/curriculum/menschen_a2_1.json',
    'assets/curriculum/menschen_a2_2.json',
  ];

  /// Bundled starter A1/A2 German-Persian dictionary asset.
  static const String starterDictionaryAsset =
      'assets/dictionary/starter_a1_a2.json';

  /// Default Gemini model identifier used for structured JSON & audio tasks.
  static const String defaultGeminiModel = 'gemini-flash-latest';

  /// Fallback Gemini models selectable in Settings before live discovery runs.
  static const List<String> availableGeminiModels = <String>[
    'gemini-flash-latest',
    'gemini-pro-latest',
    'gemini-2.5-flash',
    'gemini-2.5-pro',
  ];

  /// Default daily study goal in minutes.
  static const int defaultDailyGoalMinutes = 30;

  /// Minimum and maximum configurable daily study goal in minutes.
  static const int minDailyGoalMinutes = 10;
  static const int maxDailyGoalMinutes = 120;

  /// Default Pomodoro session length in minutes.
  static const int defaultPomodoroMinutes = 25;

  /// Selectable Pomodoro presets in minutes.
  static const List<int> pomodoroPresets = <int>[15, 25, 45];

  /// Default German TTS speech rate multiplier.
  static const double defaultTtsSpeed = 0.85;

  /// Supported German TTS speech rate presets.
  static const List<double> ttsSpeedPresets = <double>[0.7, 0.85, 1.0];

  /// Leitner 5-box spaced-repetition intervals in days.
  static const Map<int, int> leitnerBoxIntervalsDays = <int, int>{
    1: 1,
    2: 3,
    3: 7,
    4: 14,
    5: 30,
  };

  /// Total number of Lektions in Menschen A2.1.
  static const int defaultBookLektionCount = 12;

  /// Default daily reminder time (hour, 24-hour clock).
  static const int defaultDailyReminderHour = 19;

  /// Default daily reminder time (minute).
  static const int defaultDailyReminderMinute = 0;

  /// Sample sentence used to test German TTS playback in Settings.
  static const String ttsTestPhrase =
      'Hallo! Willkommen bei Glasklar. Heute lernen wir Deutsch.';
}
