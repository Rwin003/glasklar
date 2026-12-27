import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/providers/core_providers.dart';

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

    final model = ref.read(preferencesServiceProvider).geminiModel;
    final result = await ref
        .read(geminiClientProvider)
        .testConnection(apiKey: trimmed, model: model);

    if (!ref.mounted) {
      return;
    }

    result.when(
      success: (_) {
        state = state.copyWith(
          isTestingConnection: false,
          connectionSucceeded: true,
          connectionMessage: 'Connected to $model successfully.',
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
    if (!skipApiKey && state.apiKeyInput.trim().isNotEmpty) {
      await ref
          .read(secureStorageServiceProvider)
          .writeGeminiApiKey(state.apiKeyInput.trim());
    }
    await prefs.setCurrentLektionNumber(state.currentLektionNumber);
    await prefs.setDailyGoalMinutes(state.dailyGoalMinutes);

    ref.invalidate(hasApiKeyProvider);
    await ref.read(onboardingCompletedProvider.notifier).complete();

    if (ref.mounted) {
      state = state.copyWith(isSaving: false);
    }
  }
}

/// Provider exposing onboarding wizard state and actions.
final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );
