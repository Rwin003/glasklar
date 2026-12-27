import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/result.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/services/audio_recorder_service.dart';
import '../../../analytics/presentation/controllers/analytics_controller.dart';
import '../../../book/domain/entities/book_entities.dart';
import '../../../book/presentation/controllers/book_controller.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../../vocab/domain/entities/leitner_card.dart';
import '../../../vocab/presentation/controllers/vocab_controller.dart';
import '../../domain/entities/roleplay_models.dart';
import 'practice_providers.dart';

/// Immutable UI state for an active AI Voice Roleplay conversation.
class RoleplayState {
  const RoleplayState({
    this.scenario,
    this.messages = const <RoleplayMessage>[],
    this.isSending = false,
    this.isRecording = false,
    this.recordingSeconds = 0,
    this.errorMessage,
  });

  final RoleplayScenario? scenario;
  final List<RoleplayMessage> messages;
  final bool isSending;
  final bool isRecording;
  final int recordingSeconds;
  final String? errorMessage;

  RoleplayState copyWith({
    RoleplayScenario? scenario,
    List<RoleplayMessage>? messages,
    bool? isSending,
    bool? isRecording,
    int? recordingSeconds,
    String? errorMessage,
    bool clearError = false,
  }) {
    return RoleplayState(
      scenario: scenario ?? this.scenario,
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      isRecording: isRecording ?? this.isRecording,
      recordingSeconds: recordingSeconds ?? this.recordingSeconds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages multi-turn AI Voice Roleplay with native audio input & feedback.
class RoleplayController extends Notifier<RoleplayState> {
  Timer? _recordingTicker;
  StudyCurriculumContext? _curriculum;

  @override
  RoleplayState build() {
    ref.onDispose(() {
      _recordingTicker?.cancel();
    });
    return const RoleplayState();
  }

  /// Initializes a fresh chat session for [scenario] with current curriculum.
  Future<void> startScenario(RoleplayScenario scenario) async {
    _recordingTicker?.cancel();
    final currentLektion = ref
        .read(preferencesServiceProvider)
        .currentLektionNumber;
    final ctxResult = await ref.read(getStudyCurriculumContextProvider)(
      currentLektionNumber: currentLektion,
    );
    _curriculum = ctxResult.valueOrNull;

    final opening = RoleplayMessage(
      id: 'init_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      textDe: 'Hallo! Ich bin bereit für „${scenario.title}“. Fang gern an!',
      hintFa: 'سلام! آماده‌ام برای تمرین «${scenario.title}». شروع کن!',
      timestamp: DateTime.now(),
    );

    if (!ref.mounted) {
      return;
    }
    state = RoleplayState(
      scenario: scenario,
      messages: <RoleplayMessage>[opening],
    );
  }

  /// Sends a text message turn and attaches structured AI feedback under it.
  Future<void> sendTextMessage(String rawText) async {
    final text = rawText.trim();
    final scenario = state.scenario;
    if (text.isEmpty || scenario == null || state.isSending) {
      return;
    }

    final userMessage = RoleplayMessage(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      textDe: text,
      timestamp: DateTime.now(),
    );
    final priorHistory = List<RoleplayMessage>.of(state.messages);
    state = state.copyWith(
      messages: <RoleplayMessage>[...state.messages, userMessage],
      isSending: true,
      clearError: true,
    );

    await _dispatchTurn(
      scenario: scenario,
      priorHistory: priorHistory,
      pendingUserMessageId: userMessage.id,
      userText: text,
    );
  }

  /// Starts microphone recording for a native voice Roleplay turn.
  Future<void> startVoiceRecording() async {
    if (state.isRecording || state.isSending) {
      return;
    }
    final result = await ref
        .read(audioRecorderServiceProvider)
        .startRecording();
    if (!ref.mounted) {
      return;
    }
    result.when(
      success: (_) {
        _recordingTicker?.cancel();
        state = state.copyWith(
          isRecording: true,
          recordingSeconds: 0,
          clearError: true,
        );
        _recordingTicker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!ref.mounted || !state.isRecording) {
            _recordingTicker?.cancel();
            return;
          }
          final next = state.recordingSeconds + 1;
          state = state.copyWith(recordingSeconds: next);
          if (next >= 60) {
            unawaited(stopAndSendVoice());
          }
        });
      },
      failure: (failure) {
        state = state.copyWith(errorMessage: failure.message);
      },
    );
  }

  /// Stops recording and sends the captured `.m4a` bytes natively to Gemini.
  Future<void> stopAndSendVoice() async {
    _recordingTicker?.cancel();
    if (!state.isRecording) {
      return;
    }
    state = state.copyWith(isRecording: false, recordingSeconds: 0);

    final scenario = state.scenario;
    if (scenario == null) {
      return;
    }

    final recorded = await ref
        .read(audioRecorderServiceProvider)
        .stopRecording();
    if (!ref.mounted) {
      return;
    }

    final audio = recorded.valueOrNull;
    if (audio == null) {
      state = state.copyWith(errorMessage: recorded.failureOrNull?.message);
      return;
    }

    final placeholderUser = RoleplayMessage(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      textDe: '🎤 Voice message (${audio.durationSeconds}s)',
      timestamp: DateTime.now(),
    );
    final priorHistory = List<RoleplayMessage>.of(state.messages);
    state = state.copyWith(
      messages: <RoleplayMessage>[...state.messages, placeholderUser],
      isSending: true,
      clearError: true,
    );

    await _dispatchTurn(
      scenario: scenario,
      priorHistory: priorHistory,
      pendingUserMessageId: placeholderUser.id,
      userAudio: audio,
    );
  }

  Future<void> _dispatchTurn({
    required RoleplayScenario scenario,
    required List<RoleplayMessage> priorHistory,
    required String pendingUserMessageId,
    String? userText,
    RecordedAudio? userAudio,
  }) async {
    final curriculum = _curriculum ?? _fallbackCurriculum();
    final result = await ref
        .read(practiceAiServiceProvider)
        .sendRoleplayTurn(
          scenario: scenario,
          curriculum: curriculum,
          history: priorHistory,
          userText: userText,
          userAudio: userAudio,
        );
    if (!ref.mounted) {
      return;
    }

    final reply = result.valueOrNull;
    if (reply == null) {
      state = state.copyWith(
        isSending: false,
        errorMessage: result.failureOrNull?.message,
      );
      return;
    }

    final updatedMessages = state.messages.map((msg) {
      if (msg.id == pendingUserMessageId) {
        return msg.copyWith(
          textDe: reply.userTranscript ?? msg.textDe,
          correctedDe: reply.correctedDe,
          feedbackFa: reply.feedbackFa,
          suggestedVocab: reply.suggestedVocab,
        );
      }
      return msg;
    }).toList();

    updatedMessages.add(
      RoleplayMessage(
        id: 'a_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        textDe: reply.replyDe,
        hintFa: reply.replyFaHint,
        timestamp: DateTime.now(),
      ),
    );

    state = state.copyWith(messages: updatedMessages, isSending: false);

    if (reply.detectedWeaknesses.isNotEmpty) {
      await ref
          .read(practiceRepositoryProvider)
          .upsertWeaknesses(reply.detectedWeaknesses, today: DateTime.now());
      ref.invalidate(rankedWeaknessesProvider);
      ref.invalidate(analyticsDashboardProvider);
    }
  }

  /// Adds a single suggested word from a feedback card into Leitner Box 1.
  Future<Result<LeitnerImportResult>> addVocabToLeitner(
    SuggestedVocab vocab,
  ) async {
    final result = await ref
        .read(practiceRepositoryProvider)
        .importSuggestedVocabToLeitner(<SuggestedVocab>[
          vocab,
        ], today: DateTime.now());
    if (result.isSuccess) {
      ref.invalidate(vocabControllerProvider);
      ref.invalidate(todayDashboardProvider);
    }
    return result;
  }

  StudyCurriculumContext _fallbackCurriculum() {
    return StudyCurriculumContext(
      activeBookTitle: 'Menschen A2.1',
      cefrLevel: 'A2.1',
      currentLektionNumber: ref
          .read(preferencesServiceProvider)
          .currentLektionNumber,
      grammarTopics: const <String>[],
      keyVocabulary: const <String>[],
      masteredPriorBooks: const <String>[],
    );
  }
}

/// Provider exposing the active AI Voice Roleplay session.
final roleplayControllerProvider =
    NotifierProvider<RoleplayController, RoleplayState>(RoleplayController.new);
