import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import '../constants/storage_keys.dart';
import '../network/gemini_client.dart';
import '../network/gemini_models.dart';

/// Typed wrapper around [SharedPreferences] for user settings and timer snapshots.
class PreferencesService {
  const PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  // Onboarding
  bool get isOnboardingCompleted =>
      _prefs.getBool(StorageKeys.onboardingCompleted) ?? false;

  Future<void> setOnboardingCompleted(bool value) =>
      _prefs.setBool(StorageKeys.onboardingCompleted, value);

  // Study preferences
  int get dailyGoalMinutes =>
      _prefs.getInt(StorageKeys.dailyGoalMinutes) ??
      AppConstants.defaultDailyGoalMinutes;

  Future<void> setDailyGoalMinutes(int minutes) =>
      _prefs.setInt(StorageKeys.dailyGoalMinutes, minutes);

  double get ttsSpeed =>
      _prefs.getDouble(StorageKeys.ttsSpeed) ?? AppConstants.defaultTtsSpeed;

  Future<void> setTtsSpeed(double speed) =>
      _prefs.setDouble(StorageKeys.ttsSpeed, speed);

  int get currentLektionNumber =>
      _prefs.getInt(StorageKeys.currentLektionNumber) ?? 1;

  Future<void> setCurrentLektionNumber(int number) =>
      _prefs.setInt(StorageKeys.currentLektionNumber, number);

  String get geminiModel {
    final stored = _prefs.getString(StorageKeys.geminiModel);
    if (stored == null || stored.trim().isEmpty) {
      return AppConstants.defaultGeminiModel;
    }
    return GeminiClient.normalizeModelId(stored);
  }

  Future<void> setGeminiModel(String model) => _prefs.setString(
    StorageKeys.geminiModel,
    GeminiClient.normalizeModelId(model),
  );

  List<GeminiModelInfo> get discoveredGeminiModels {
    final raw = _prefs.getString(StorageKeys.discoveredGeminiModels);
    if (raw == null || raw.trim().isEmpty) {
      return const <GeminiModelInfo>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <GeminiModelInfo>[];
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(GeminiModelInfo.fromJson)
          .where((model) => model.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const <GeminiModelInfo>[];
    }
  }

  Future<void> setDiscoveredGeminiModels(List<GeminiModelInfo> models) =>
      _prefs.setString(
        StorageKeys.discoveredGeminiModels,
        jsonEncode(models.map((m) => m.toJson()).toList()),
      );

  // Reminder preferences
  bool get dailyReminderEnabled =>
      _prefs.getBool(StorageKeys.dailyReminderEnabled) ?? false;

  Future<void> setDailyReminderEnabled(bool enabled) =>
      _prefs.setBool(StorageKeys.dailyReminderEnabled, enabled);

  int get dailyReminderHour =>
      _prefs.getInt(StorageKeys.dailyReminderHour) ??
      AppConstants.defaultDailyReminderHour;

  int get dailyReminderMinute =>
      _prefs.getInt(StorageKeys.dailyReminderMinute) ??
      AppConstants.defaultDailyReminderMinute;

  Future<void> setDailyReminderTime({
    required int hour,
    required int minute,
  }) async {
    await _prefs.setInt(StorageKeys.dailyReminderHour, hour);
    await _prefs.setInt(StorageKeys.dailyReminderMinute, minute);
  }

  bool get weeklyExamReminderEnabled =>
      _prefs.getBool(StorageKeys.weeklyExamReminderEnabled) ?? false;

  Future<void> setWeeklyExamReminderEnabled(bool enabled) =>
      _prefs.setBool(StorageKeys.weeklyExamReminderEnabled, enabled);

  // Background-safe study timer snapshot
  bool get timerIsRunning =>
      _prefs.getBool(StorageKeys.timerIsRunning) ?? false;

  int? get timerStartedAtMs => _prefs.getInt(StorageKeys.timerStartedAtMs);

  int get timerAccumulatedSeconds =>
      _prefs.getInt(StorageKeys.timerAccumulatedSeconds) ?? 0;

  String get timerMode =>
      _prefs.getString(StorageKeys.timerMode) ?? 'stopwatch';

  int get timerPomodoroMinutes =>
      _prefs.getInt(StorageKeys.timerPomodoroMinutes) ??
      AppConstants.defaultPomodoroMinutes;

  String get timerCategory =>
      _prefs.getString(StorageKeys.timerCategory) ?? 'book';

  /// Atomically persists the active timer state so app restarts preserve elapsed time.
  Future<void> saveTimerSnapshot({
    required bool isRunning,
    required int? startedAtMs,
    required int accumulatedSeconds,
    required String mode,
    required int pomodoroMinutes,
    required String category,
  }) async {
    await _prefs.setBool(StorageKeys.timerIsRunning, isRunning);
    if (startedAtMs == null) {
      await _prefs.remove(StorageKeys.timerStartedAtMs);
    } else {
      await _prefs.setInt(StorageKeys.timerStartedAtMs, startedAtMs);
    }
    await _prefs.setInt(
      StorageKeys.timerAccumulatedSeconds,
      accumulatedSeconds,
    );
    await _prefs.setString(StorageKeys.timerMode, mode);
    await _prefs.setInt(StorageKeys.timerPomodoroMinutes, pomodoroMinutes);
    await _prefs.setString(StorageKeys.timerCategory, category);
  }
}
