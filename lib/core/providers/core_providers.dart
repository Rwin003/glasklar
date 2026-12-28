import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../network/gemini_client.dart';
import '../services/audio_recorder_service.dart';
import '../services/notification_service.dart';
import '../services/preferences_service.dart';
import '../services/secure_storage_service.dart';
import '../services/tts_service.dart';

/// Overridden in `main()` (and in tests) with an initialized [SharedPreferences].
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(
    'sharedPreferencesProvider must be overridden inside ProviderScope.',
  ),
);

/// Provides typed access to persisted user preferences and timer state.
final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService(ref.watch(sharedPreferencesProvider));
});

/// Provides encrypted storage for the Gemini API key.
final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(FlutterKeyValueSecureStorage());
});

/// Provides the lazily opened SQLite database singleton with FTS5 enabled.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Provides offline German text-to-speech playback.
final ttsServiceProvider = Provider<TtsService>((ref) => FlutterTtsService());

/// Provides optional local reminder scheduling.
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => LocalNotificationService(),
);

/// Provides the injectable Gemini REST client with automatic model-fallback persistence.
final geminiClientProvider = Provider<GeminiClient>((ref) {
  final prefs = ref.watch(preferencesServiceProvider);
  final client = GeminiClient(
    cachedModelsProvider: () => prefs.discoveredGeminiModels,
    onModelFallback: (newModel, discoveredModels) async {
      await prefs.setGeminiModel(newModel);
      if (discoveredModels.isNotEmpty) {
        await prefs.setDiscoveredGeminiModels(discoveredModels);
      }
    },
  );
  ref.onDispose(client.dispose);
  return client;
});

/// Provides microphone voice capture for Roleplay and Sprechen tasks.
final audioRecorderServiceProvider = Provider<AudioRecorderService>((ref) {
  final recorder = RecordAudioService();
  ref.onDispose(recorder.dispose);
  return recorder;
});

/// Controls the active tab index in the 4-tab floating glass shell.
class SelectedTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  /// Switches to tab [index] (`0 = Today`, `1 = Book`, `2 = Practice`, `3 = Vocab`).
  void select(int index) {
    if (index >= 0 && index < 4) {
      state = index;
    }
  }
}

/// Active tab index provider (`0 = Today`, `1 = Book`, `2 = Practice`, `3 = Vocab`).
final selectedTabProvider = NotifierProvider<SelectedTabNotifier, int>(
  SelectedTabNotifier.new,
);

/// Reactive flag indicating whether first-launch onboarding has been completed.
class OnboardingCompletedNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(preferencesServiceProvider).isOnboardingCompleted;
  }

  /// Marks onboarding complete and persists it.
  Future<void> complete() async {
    await ref.read(preferencesServiceProvider).setOnboardingCompleted(true);
    state = true;
  }
}

/// Whether the user has completed the 3-step first-launch onboarding flow.
final onboardingCompletedProvider =
    NotifierProvider<OnboardingCompletedNotifier, bool>(
      OnboardingCompletedNotifier.new,
    );

/// Reactive flag indicating whether a Gemini API key is currently stored.
final hasApiKeyProvider = FutureProvider<bool>((ref) async {
  return ref.watch(secureStorageServiceProvider).hasGeminiApiKey();
});
