import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/network/gemini_client.dart';
import '../../../../core/network/gemini_models.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../book/presentation/controllers/book_controller.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../../vocab/domain/entities/dictionary_entry.dart';
import '../../../vocab/presentation/controllers/dictionary_controller.dart';
import '../../../vocab/presentation/controllers/vocab_controller.dart';
import '../../data/backup_service_impl.dart';
import '../../domain/entities/backup_payload.dart';
import '../../domain/services/backup_service.dart';

/// Provides JSON backup export and transactional restore services.
final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupServiceImpl(
    appDatabase: ref.watch(appDatabaseProvider),
    preferences: ref.watch(preferencesServiceProvider),
  );
});

/// Immutable state backing the Settings screen.
class SettingsState {
  const SettingsState({
    required this.apiKey,
    required this.geminiModel,
    required this.dailyGoalMinutes,
    required this.currentLektionNumber,
    required this.ttsSpeed,
    required this.dailyReminderEnabled,
    required this.dailyReminderHour,
    required this.dailyReminderMinute,
    required this.weeklyExamReminderEnabled,
    required this.availableModels,
    this.isRefreshingModels = false,
    this.isTestingConnection = false,
    this.connectionMessage,
    this.connectionSucceeded,
  });

  final String apiKey;
  final String geminiModel;
  final int dailyGoalMinutes;
  final int currentLektionNumber;
  final double ttsSpeed;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final bool weeklyExamReminderEnabled;
  final List<GeminiModelInfo> availableModels;
  final bool isRefreshingModels;
  final bool isTestingConnection;
  final String? connectionMessage;
  final bool? connectionSucceeded;

  SettingsState copyWith({
    String? apiKey,
    String? geminiModel,
    int? dailyGoalMinutes,
    int? currentLektionNumber,
    double? ttsSpeed,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? weeklyExamReminderEnabled,
    List<GeminiModelInfo>? availableModels,
    bool? isRefreshingModels,
    bool? isTestingConnection,
    String? connectionMessage,
    bool? connectionSucceeded,
    bool clearConnectionStatus = false,
  }) {
    return SettingsState(
      apiKey: apiKey ?? this.apiKey,
      geminiModel: geminiModel ?? this.geminiModel,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      currentLektionNumber: currentLektionNumber ?? this.currentLektionNumber,
      ttsSpeed: ttsSpeed ?? this.ttsSpeed,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      weeklyExamReminderEnabled:
          weeklyExamReminderEnabled ?? this.weeklyExamReminderEnabled,
      availableModels: availableModels ?? this.availableModels,
      isRefreshingModels: isRefreshingModels ?? this.isRefreshingModels,
      isTestingConnection: isTestingConnection ?? this.isTestingConnection,
      connectionMessage: clearConnectionStatus
          ? null
          : (connectionMessage ?? this.connectionMessage),
      connectionSucceeded: clearConnectionStatus
          ? null
          : (connectionSucceeded ?? this.connectionSucceeded),
    );
  }
}

/// Manages secure Gemini credentials, goals, reminders, and TTS settings.
class SettingsController extends AsyncNotifier<SettingsState> {
  static List<GeminiModelInfo> _fallbackModels() => AppConstants
      .availableGeminiModels
      .map((id) => GeminiModelInfo(id: id, displayName: id))
      .toList();

  @override
  Future<SettingsState> build() async {
    final prefs = ref.watch(preferencesServiceProvider);
    final apiKey =
        await ref.read(secureStorageServiceProvider).readGeminiApiKey() ?? '';
    final cachedModels = prefs.discoveredGeminiModels;
    return SettingsState(
      apiKey: apiKey,
      geminiModel: prefs.geminiModel,
      dailyGoalMinutes: prefs.dailyGoalMinutes,
      currentLektionNumber: prefs.currentLektionNumber,
      ttsSpeed: prefs.ttsSpeed,
      dailyReminderEnabled: prefs.dailyReminderEnabled,
      dailyReminderHour: prefs.dailyReminderHour,
      dailyReminderMinute: prefs.dailyReminderMinute,
      weeklyExamReminderEnabled: prefs.weeklyExamReminderEnabled,
      availableModels: cachedModels.isNotEmpty
          ? cachedModels
          : _fallbackModels(),
    );
  }

  Future<bool> saveApiKey(String rawKey) async {
    final current = state.value;
    if (current == null) {
      return false;
    }
    final trimmed = rawKey.trim();
    final result = await ref
        .read(secureStorageServiceProvider)
        .writeGeminiApiKey(trimmed);
    if (!ref.mounted) {
      return result.isSuccess;
    }
    if (result.isSuccess) {
      ref.invalidate(hasApiKeyProvider);
      state = AsyncData<SettingsState>(
        current.copyWith(
          apiKey: trimmed,
          connectionSucceeded: null,
          connectionMessage: trimmed.isEmpty
              ? 'API key cleared. Offline mode active.'
              : 'API key saved securely.',
        ),
      );
    }
    return result.isSuccess;
  }

  /// Refreshes the live list of active Gemini models and migrates deprecated defaults.
  Future<void> refreshAvailableModels(String rawKey) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    final key = rawKey.trim().isNotEmpty ? rawKey.trim() : current.apiKey;
    if (key.isEmpty) {
      state = AsyncData<SettingsState>(
        current.copyWith(
          connectionSucceeded: false,
          connectionMessage:
              'Enter a Gemini API key first to fetch active models.',
        ),
      );
      return;
    }

    state = AsyncData<SettingsState>(
      current.copyWith(isRefreshingModels: true, clearConnectionStatus: true),
    );

    final result = await ref
        .read(geminiClientProvider)
        .listAvailableModels(apiKey: key);

    if (!ref.mounted) {
      return;
    }

    await result.when(
      success: (models) async {
        final prefs = ref.read(preferencesServiceProvider);
        await prefs.setDiscoveredGeminiModels(models);

        final resolved = _resolvePreferredModel(
          currentModel: current.geminiModel,
          discoveredModels: models,
        );
        final switched = resolved != current.geminiModel;
        if (switched) {
          await prefs.setGeminiModel(resolved);
        }
        if (!ref.mounted) {
          return;
        }
        state = AsyncData<SettingsState>(
          current.copyWith(
            apiKey: key,
            geminiModel: resolved,
            availableModels: models,
            isRefreshingModels: false,
            connectionSucceeded: true,
            connectionMessage: switched
                ? 'Switched to $resolved (${models.length} active models found).'
                : 'Loaded ${models.length} active models.',
          ),
        );
      },
      failure: (failure) async {
        state = AsyncData<SettingsState>(
          current.copyWith(
            isRefreshingModels: false,
            connectionSucceeded: false,
            connectionMessage: failure.message,
          ),
        );
      },
    );
  }

  Future<void> testConnection(String rawKey) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) {
      state = AsyncData<SettingsState>(
        current.copyWith(
          connectionSucceeded: false,
          connectionMessage: 'Please enter a Gemini API key first.',
        ),
      );
      return;
    }

    state = AsyncData<SettingsState>(
      current.copyWith(isTestingConnection: true, clearConnectionStatus: true),
    );

    final client = ref.read(geminiClientProvider);
    final prefs = ref.read(preferencesServiceProvider);

    final discoveryResult = await client.listAvailableModels(apiKey: trimmed);
    if (!ref.mounted) {
      return;
    }

    final models = discoveryResult.valueOrNull;
    if (models == null) {
      state = AsyncData<SettingsState>(
        current.copyWith(
          isTestingConnection: false,
          connectionSucceeded: false,
          connectionMessage: discoveryResult.failureOrNull?.message,
        ),
      );
      return;
    }

    await prefs.setDiscoveredGeminiModels(models);
    final targetModel = _resolvePreferredModel(
      currentModel: current.geminiModel,
      discoveredModels: models,
    );
    final autoSwitched = targetModel != current.geminiModel;
    if (autoSwitched) {
      await prefs.setGeminiModel(targetModel);
    }

    String? usedModel;
    final result = await client.testConnection(
      apiKey: trimmed,
      model: targetModel,
      onModelUsed: (model) => usedModel = model,
    );

    if (!ref.mounted) {
      return;
    }
    final verifiedModel = prefs.geminiModel;
    final usedTemporaryFallback =
        usedModel != null && usedModel != verifiedModel;
    final switchedFromOriginal =
        autoSwitched || verifiedModel != current.geminiModel;
    final successMessage = usedTemporaryFallback
        ? 'Connection verified via temporary fallback ($usedModel; $verifiedModel is busy).'
        : (switchedFromOriginal
              ? 'Switched to $verifiedModel and verified connection.'
              : 'Connection verified ($verifiedModel).');
    result.when(
      success: (_) {
        state = AsyncData<SettingsState>(
          current.copyWith(
            apiKey: trimmed,
            geminiModel: verifiedModel,
            availableModels: models,
            isTestingConnection: false,
            connectionSucceeded: true,
            connectionMessage: successMessage,
          ),
        );
      },
      failure: (failure) {
        state = AsyncData<SettingsState>(
          current.copyWith(
            geminiModel: verifiedModel,
            availableModels: models,
            isTestingConnection: false,
            connectionSucceeded: false,
            connectionMessage: failure.message,
          ),
        );
      },
    );
  }

  String _resolvePreferredModel({
    required String currentModel,
    required List<GeminiModelInfo> discoveredModels,
  }) {
    final normalizedCurrent = GeminiClient.normalizeModelId(currentModel);
    final inList = discoveredModels.any((m) => m.id == normalizedCurrent);
    final best = GeminiClient.pickBestDefaultFlashModel(discoveredModels);
    if (!inList && best != null) {
      return best.id;
    }
    if (best != null &&
        GeminiClient.isDeprecatedModelId(normalizedCurrent) &&
        !GeminiClient.isDeprecatedModelId(best.id) &&
        best.id != normalizedCurrent) {
      return best.id;
    }
    return normalizedCurrent;
  }

  Future<void> setGeminiModel(String model) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    final normalized = GeminiClient.normalizeModelId(model);
    await ref.read(preferencesServiceProvider).setGeminiModel(normalized);
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(
      current.copyWith(geminiModel: normalized, clearConnectionStatus: true),
    );
  }

  Future<void> setDailyGoalMinutes(int minutes) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    final clamped = minutes.clamp(
      AppConstants.minDailyGoalMinutes,
      AppConstants.maxDailyGoalMinutes,
    );
    await ref.read(preferencesServiceProvider).setDailyGoalMinutes(clamped);
    ref.invalidate(todayDashboardProvider);
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(
      current.copyWith(dailyGoalMinutes: clamped),
    );
  }

  Future<void> setCurrentLektion(int number) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    await ref.read(preferencesServiceProvider).setCurrentLektionNumber(number);
    ref.invalidate(todayDashboardProvider);
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(
      current.copyWith(currentLektionNumber: number),
    );
  }

  Future<void> setTtsSpeed(double speed) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    await ref.read(preferencesServiceProvider).setTtsSpeed(speed);
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(current.copyWith(ttsSpeed: speed));
  }

  Future<void> testTtsVoice() async {
    final speed = state.value?.ttsSpeed ?? AppConstants.defaultTtsSpeed;
    await ref
        .read(ttsServiceProvider)
        .speak(AppConstants.ttsTestPhrase, speed: speed);
  }

  Future<void> toggleDailyReminder(bool enabled) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    await ref.read(preferencesServiceProvider).setDailyReminderEnabled(enabled);
    final notifications = ref.read(notificationServiceProvider);
    if (enabled) {
      await notifications.scheduleDailyReview(
        hour: current.dailyReminderHour,
        minute: current.dailyReminderMinute,
      );
    } else {
      await notifications.cancelDailyReview();
    }
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(
      current.copyWith(dailyReminderEnabled: enabled),
    );
  }

  Future<void> setDailyReminderTime({
    required int hour,
    required int minute,
  }) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    await ref
        .read(preferencesServiceProvider)
        .setDailyReminderTime(hour: hour, minute: minute);
    if (current.dailyReminderEnabled) {
      await ref
          .read(notificationServiceProvider)
          .scheduleDailyReview(hour: hour, minute: minute);
    }
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(
      current.copyWith(dailyReminderHour: hour, dailyReminderMinute: minute),
    );
  }

  Future<void> toggleWeeklyExamReminder(bool enabled) async {
    final current = state.value;
    if (current == null) {
      return;
    }
    await ref
        .read(preferencesServiceProvider)
        .setWeeklyExamReminderEnabled(enabled);
    final notifications = ref.read(notificationServiceProvider);
    if (enabled) {
      await notifications.scheduleWeeklyExamReminder();
    } else {
      await notifications.cancelWeeklyExamReminder();
    }
    if (!ref.mounted) {
      return;
    }
    state = AsyncData<SettingsState>(
      current.copyWith(weeklyExamReminderEnabled: enabled),
    );
  }

  /// Opens a `.db`/`.sqlite` file picker and imports entries into the FTS5 dictionary.
  Future<Result<DictionaryImportResult>> importOfflineDictionaryDb() async {
    File? tempFile;
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const <String>['db', 'sqlite', 'sqlite3'],
      );
      if (file == null) {
        return const Err<DictionaryImportResult>(
          ValidationFailure(message: 'Import cancelled.'),
        );
      }

      String? dbPath = file.path;
      if (dbPath == null || dbPath.isEmpty) {
        final bytes = await file.readAsBytes();
        final tempDir = await getTemporaryDirectory();
        tempFile = File(
          p.join(
            tempDir.path,
            'import_dict_${DateTime.now().millisecondsSinceEpoch}.db',
          ),
        );
        await tempFile.writeAsBytes(bytes, flush: true);
        dbPath = tempFile.path;
      }

      final result = await ref
          .read(dictionaryRepositoryProvider)
          .importExternalSqliteDb(dbPath);
      if (result.isSuccess) {
        ref.invalidate(dictionaryWordCountProvider);
      }
      return result;
    } catch (e) {
      return Err<DictionaryImportResult>(
        StorageFailure(
          message: 'Could not read the selected SQLite dictionary file.',
          cause: e,
        ),
      );
    } finally {
      if (tempFile != null && await tempFile.exists()) {
        await tempFile.delete();
      }
    }
  }

  /// Exports study progress (excluding secrets) to a user-selected JSON file.
  Future<Result<String>> exportBackupToFile() async {
    final backupResult = await ref
        .read(backupServiceProvider)
        .exportBackupJson();
    final json = backupResult.valueOrNull;
    if (json == null) {
      return Err<String>(backupResult.failureOrNull!);
    }

    try {
      final dateKey = AppDateUtils.formatIsoDate(DateTime.now());
      final fileName = 'glasklar_backup_$dateKey.json';
      final savedPath = await FilePicker.saveFile(
        fileName: fileName,
        bytes: utf8.encode(json),
      );
      if (savedPath == null) {
        return const Err<String>(
          ValidationFailure(message: 'Export cancelled.'),
        );
      }
      return Success<String>(fileName);
    } catch (e) {
      return Err<String>(
        StorageFailure(message: 'Could not save backup file.', cause: e),
      );
    }
  }

  /// Picks a JSON backup file and returns its decoded string for confirmation.
  Future<Result<String>> pickBackupJsonFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
      );
      if (file == null) {
        return const Err<String>(
          ValidationFailure(message: 'Import cancelled.'),
        );
      }
      final bytes = await file.readAsBytes();
      return Success<String>(utf8.decode(bytes));
    } catch (e) {
      return Err<String>(
        StorageFailure(
          message: 'Could not read the selected backup file.',
          cause: e,
        ),
      );
    }
  }

  /// Restores a previously validated JSON backup string and refreshes providers.
  Future<Result<BackupRestoreSummary>> restoreBackupJson(String rawJson) async {
    final result = await ref
        .read(backupServiceProvider)
        .restoreBackupJson(rawJson);
    if (result.isSuccess) {
      ref.invalidate(todayDashboardProvider);
      ref.invalidate(bookControllerProvider);
      ref.invalidate(activeBookLektionsProvider);
      ref.invalidate(vocabControllerProvider);
      ref.invalidate(dictionaryWordCountProvider);
      ref.invalidateSelf();
    }
    return result;
  }
}

/// Provider exposing editable Settings state.
final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, SettingsState>(
      SettingsController.new,
    );
