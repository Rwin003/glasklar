/// Keys used with `SharedPreferences` and `FlutterSecureStorage`.
abstract final class StorageKeys {
  // Secure storage keys
  static const String geminiApiKey = 'gemini_api_key';

  // SharedPreferences keys
  static const String onboardingCompleted = 'onboarding_completed';
  static const String dailyGoalMinutes = 'daily_goal_minutes';
  static const String ttsSpeed = 'tts_speed';
  static const String currentLektionNumber = 'current_lektion_number';
  static const String geminiModel = 'gemini_model';
  static const String discoveredGeminiModels = 'discovered_gemini_models';
  static const String dailyReminderEnabled = 'daily_reminder_enabled';
  static const String dailyReminderHour = 'daily_reminder_hour';
  static const String dailyReminderMinute = 'daily_reminder_minute';
  static const String weeklyExamReminderEnabled =
      'weekly_exam_reminder_enabled';

  // Background-safe study timer snapshot keys
  static const String timerIsRunning = 'timer_is_running';
  static const String timerStartedAtMs = 'timer_started_at_ms';
  static const String timerAccumulatedSeconds = 'timer_accumulated_seconds';
  static const String timerMode = 'timer_mode';
  static const String timerPomodoroMinutes = 'timer_pomodoro_minutes';
  static const String timerCategory = 'timer_category';
}
