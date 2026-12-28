import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/gemini_client.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/services/preferences_service.dart';

/// Immutable UI state for the 3-step first-launch onboarding wizard.
class OnboardingState {
  const OnboardingState({
    this.stepIndex = 0,
    this.apiKeyInput = '',
    this.currentLektionNumber = 1,
    this.dailyGoalMinutes = AppConstants.defaultDailyGoalMinutes,
    this.isTestingConnection = false,
    this.connectionMessage,
    this.connectionSucceeded,
    this.isSaving = false,
  });

  final int stepIndex;
  final String apiKeyInput;
  final int currentLektionNumber;
  final int dailyGoalMinutes;
  final bool isTestingConnection;
  final String? connectionMessage;
  final bool? connectionSucceeded;
  final bool isSaving;

  OnboardingState copyWith({
    int? stepIndex,
    String? apiKeyInput,
    int? currentLektionNumber,
    int? dailyGoalMinutes,
    bool? isTestingConnection,
    String? connectionMessage,
    bool? connectionSucceeded,
    bool clearConnectionStatus = false,
    bool? isSaving,
  }) {
    return OnboardingState(
      stepIndex: stepIndex ?? this.stepIndex,
      apiKeyInput: apiKeyInput ?? this.apiKeyInput,
      currentLektionNumber: currentLektionNumber ?? this.currentLektionNumber,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      isTestingConnection: isTestingConnection ?? this.isTestingConnection,
      connectionMessage: clearConnectionStatus
          ? null
          : (connectionMessage ?? this.connectionMessage),
      connectionSucceeded: clearConnectionStatus
          ? null
          : (connectionSucceeded ?? this.connectionSucceeded),
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// Riverpod controller orchestrating the 3-step onboarding flow.
class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() => const OnboardingState();

  void setStep(int index) {
    if (index >= 0 && index < 3) {
      state = state.copyWith(stepIndex: index);
    }
  }

  void updateApiKey(String value) {
    state = state.copyWith(apiKeyInput: value, clearConnectionStatus: true);
  }

  void selectLektion(int number) {
    state = state.copyWith(currentLektionNumber: number);
  }

  void setDailyGoalMinutes(int minutes) {
    state = state.copyWith(
      dailyGoalMinutes: minutes.clamp(
        AppConstants.minDailyGoalMinutes,
        AppConstants.maxDailyGoalMinutes,
      ),
    );
  }

  /// Verifies the entered Gemini API key without saving it yet.
  Future<void> testConnection() async {
    final trimmed = state.apiKeyInput.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        connectionSucceeded: false,
        connectionMessage: 'Enter an API key first, or skip for offline mode.',
      );
      return;
    }

    state = state.copyWith(
      isTestingConnection: true,
      clearConnectionStatus: true,
    );

    final client = ref.read(geminiClientProvider);
    final prefs = ref.read(preferencesServiceProvider);
    var targetModel = prefs.geminiModel;

    final discovery = await client.listAvailableModels(apiKey: trimmed);
    if (!ref.mounted) {
      return;
    }
    final models = discovery.valueOrNull;
    if (models != null && models.isNotEmpty) {
      await prefs.setDiscoveredGeminiModels(models);
      final best = GeminiClient.pickBestDefaultFlashModel(models);
      if (best != null &&
          (!models.any((m) => m.id == targetModel) ||
              (GeminiClient.isDeprecatedModelId(targetModel) &&
                  !GeminiClient.isDeprecatedModelId(best.id)))) {
        targetModel = best.id;
        await prefs.setGeminiModel(targetModel);
      }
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
    result.when(
      success: (_) {
        state = state.copyWith(
          isTestingConnection: false,
          connectionSucceeded: true,
          connectionMessage: usedTemporaryFallback
              ? 'Connected via temporary fallback ($usedModel; $verifiedModel is busy).'
              : 'Connected to $verifiedModel successfully.',
        );
      },
      failure: (failure) {
        state = state.copyWith(
          isTestingConnection: false,
          connectionSucceeded: false,
          connectionMessage: failure.message,
        );
      },
    );
  }

  /// Persists onboarding choices and unlocks the main 4-tab shell.
  Future<void> completeOnboarding({required bool skipApiKey}) async {
    state = state.copyWith(isSaving: true);

    final prefs = ref.read(preferencesServiceProvider);
    final client = ref.read(geminiClientProvider);
    final trimmedKey = state.apiKeyInput.trim();
    if (!skipApiKey && trimmedKey.isNotEmpty) {
      await ref
          .read(secureStorageServiceProvider)
          .writeGeminiApiKey(trimmedKey);
      // Silently discover the latest active Flash model without blocking onboarding.
      unawaited(
        _silentlySelectBestModel(
          client: client,
          prefs: prefs,
          apiKey: trimmedKey,
        ),
      );
    }
    await prefs.setCurrentLektionNumber(state.currentLektionNumber);
    await prefs.setDailyGoalMinutes(state.dailyGoalMinutes);

    ref.invalidate(hasApiKeyProvider);
    await ref.read(onboardingCompletedProvider.notifier).complete();

    if (ref.mounted) {
      state = state.copyWith(isSaving: false);
    }
  }

  Future<void> _silentlySelectBestModel({
    required GeminiClient client,
    required PreferencesService prefs,
    required String apiKey,
  }) async {
    try {
      final result = await client.listAvailableModels(apiKey: apiKey);
      final models = result.valueOrNull;
      if (models == null || models.isEmpty) {
        return;
      }
      await prefs.setDiscoveredGeminiModels(models);
      final best = GeminiClient.pickBestDefaultFlashModel(models);
      if (best != null) {
        await prefs.setGeminiModel(best.id);
      }
    } catch (_) {
      // Never block or crash onboarding when offline.
    }
  }
}

/// Provider exposing onboarding wizard state and actions.
final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );
