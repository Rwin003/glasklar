import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/result.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/services/audio_recorder_service.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../analytics/presentation/controllers/analytics_controller.dart';
import '../../../book/domain/entities/book_entities.dart';
import '../../../book/presentation/controllers/book_controller.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../../vocab/domain/entities/leitner_card.dart';
import '../../../vocab/presentation/controllers/vocab_controller.dart';
import '../../domain/entities/roleplay_models.dart';
import '../../domain/entities/weekly_exam_models.dart';
import '../../domain/services/exam_scoring_service.dart';
import 'practice_providers.dart';

/// Immutable UI state driving the 4-step Mini-Goethe Weekly Exam flow.
class WeeklyExamState {
  const WeeklyExamState({
    this.isGenerating = false,
    this.isGrading = false,
    this.stepIndex = 0,
    this.blueprint,
    this.errorMessage,
    this.lesenAnswers = const <int, int>{},
    this.hoerenAnswers = const <int, int>{},
    this.hoerenReplayCount = 0,
    this.hoerenSpeed = 0.85,
    this.schreibenText = '',
    this.schreibenEval,
    this.sprechenFallbackText = '',
    this.isRecording = false,
    this.recordingSeconds = 0,
    this.recordedAudio,
    this.sprechenEval,
    this.savedExam,
  });

  final bool isGenerating;
  final bool isGrading;

  /// `0 = Lesen`, `1 = Hören`, `2 = Schreiben`, `3 = Sprechen`, `4 = Summary`.
  final int stepIndex;
  final ExamBlueprint? blueprint;
  final String? errorMessage;

  final Map<int, int> lesenAnswers;
  final Map<int, int> hoerenAnswers;
  final int hoerenReplayCount;
  final double hoerenSpeed;

  final String schreibenText;
  final SkillEvaluation? schreibenEval;

  final String sprechenFallbackText;
  final bool isRecording;
  final int recordingSeconds;
  final RecordedAudio? recordedAudio;
  final SkillEvaluation? sprechenEval;

  final WeeklyExamRecord? savedExam;

  List<SuggestedVocab> get allMissedVocab => <SuggestedVocab>[
    ...?schreibenEval?.missedVocab,
    ...?sprechenEval?.missedVocab,
  ];

  WeeklyExamState copyWith({
    bool? isGenerating,
    bool? isGrading,
    int? stepIndex,
    ExamBlueprint? blueprint,
    String? errorMessage,
    bool clearError = false,
    Map<int, int>? lesenAnswers,
    Map<int, int>? hoerenAnswers,
    int? hoerenReplayCount,
    double? hoerenSpeed,
    String? schreibenText,
    SkillEvaluation? schreibenEval,
    String? sprechenFallbackText,
    bool? isRecording,
    int? recordingSeconds,
    RecordedAudio? recordedAudio,
    bool clearAudio = false,
    SkillEvaluation? sprechenEval,
    WeeklyExamRecord? savedExam,
  }) {
    return WeeklyExamState(
      isGenerating: isGenerating ?? this.isGenerating,
      isGrading: isGrading ?? this.isGrading,
      stepIndex: stepIndex ?? this.stepIndex,
      blueprint: blueprint ?? this.blueprint,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lesenAnswers: lesenAnswers ?? this.lesenAnswers,
      hoerenAnswers: hoerenAnswers ?? this.hoerenAnswers,
      hoerenReplayCount: hoerenReplayCount ?? this.hoerenReplayCount,
      hoerenSpeed: hoerenSpeed ?? this.hoerenSpeed,
      schreibenText: schreibenText ?? this.schreibenText,
      schreibenEval: schreibenEval ?? this.schreibenEval,
      sprechenFallbackText: sprechenFallbackText ?? this.sprechenFallbackText,
      isRecording: isRecording ?? this.isRecording,
      recordingSeconds: recordingSeconds ?? this.recordingSeconds,
      recordedAudio: clearAudio ? null : (recordedAudio ?? this.recordedAudio),
      sprechenEval: sprechenEval ?? this.sprechenEval,
      savedExam: savedExam ?? this.savedExam,
    );
  }
}

/// Manages generation, navigation, audio, grading, and persistence of an exam.
class WeeklyExamController extends Notifier<WeeklyExamState> {
  Timer? _recordingTicker;
  StudyCurriculumContext? _curriculum;

  @override
  WeeklyExamState build() {
    ref.onDispose(() {
      _recordingTicker?.cancel();
      unawaited(ref.read(ttsServiceProvider).stop());
    });
    return const WeeklyExamState();
  }

  /// Requests a fresh 4-skill exam tailored to curriculum & top weaknesses.
  Future<void> generateExam() async {
    _recordingTicker?.cancel();
    state = const WeeklyExamState(isGenerating: true);

    final currentLektion = ref
        .read(preferencesServiceProvider)
        .currentLektionNumber;
    final ctxResult = await ref.read(getStudyCurriculumContextProvider)(
      currentLektionNumber: currentLektion,
    );
    _curriculum = ctxResult.valueOrNull ?? _fallbackCurriculum(currentLektion);

    final weaknesses =
        (await ref.read(practiceRepositoryProvider).getRankedWeaknesses())
            .valueOrNull ??
        const <WeaknessRecord>[];

    final result = await ref
        .read(practiceAiServiceProvider)
        .generateWeeklyExam(
          curriculum: _curriculum!,
          topWeaknesses: weaknesses,
        );

    if (!ref.mounted) {
      return;
    }

    result.when(
      success: (blueprint) {
        state = state.copyWith(isGenerating: false, blueprint: blueprint);
      },
      failure: (failure) {
        state = state.copyWith(
          isGenerating: false,
          errorMessage: failure.message,
        );
      },
    );
  }

  void selectLesenAnswer(int questionIndex, int optionIndex) {
    final updated = Map<int, int>.from(state.lesenAnswers);
    updated[questionIndex] = optionIndex;
    state = state.copyWith(lesenAnswers: updated);
  }

  void selectHoerenAnswer(int questionIndex, int optionIndex) {
    final updated = Map<int, int>.from(state.hoerenAnswers);
    updated[questionIndex] = optionIndex;
    state = state.copyWith(hoerenAnswers: updated);
  }

  void setHoerenSpeed(double speed) {
    state = state.copyWith(hoerenSpeed: speed);
  }

  Future<void> playHoerenScript() async {
    final script = state.blueprint?.hoerenScriptDe;
    if (script == null || script.isEmpty) {
      return;
    }
    state = state.copyWith(hoerenReplayCount: state.hoerenReplayCount + 1);
    await ref.read(ttsServiceProvider).speak(script, speed: state.hoerenSpeed);
  }

  Future<void> stopHoerenScript() async {
    await ref.read(ttsServiceProvider).stop();
  }

  void updateSchreibenText(String value) {
    state = state.copyWith(schreibenText: value, clearError: true);
  }

  void updateSprechenFallback(String value) {
    state = state.copyWith(sprechenFallbackText: value, clearError: true);
  }

  void goToStep(int step) {
    if (step >= 0 && step <= 4) {
      unawaited(ref.read(ttsServiceProvider).stop());
      state = state.copyWith(stepIndex: step, clearError: true);
    }
  }

  /// Grades Schreiben via Gemini Flash and advances to Sprechen (step 3).
  Future<void> gradeSchreibenAndContinue() async {
    final blueprint = state.blueprint;
    final essay = state.schreibenText.trim();
    if (blueprint == null || essay.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Write a short German response before continuing.',
      );
      return;
    }

    state = state.copyWith(isGrading: true, clearError: true);
    final result = await ref
        .read(practiceAiServiceProvider)
        .gradeSchreiben(
          curriculum:
              _curriculum ??
              _fallbackCurriculum(
                ref.read(preferencesServiceProvider).currentLektionNumber,
              ),
          promptDe: blueprint.schreibenPromptDe,
          userEssay: essay,
        );
    if (!ref.mounted) {
      return;
    }

    result.when(
      success: (eval) {
        state = state.copyWith(
          isGrading: false,
          schreibenEval: eval,
          stepIndex: 3,
        );
      },
      failure: (failure) {
        state = state.copyWith(isGrading: false, errorMessage: failure.message);
      },
    );
  }

  /// Starts recording the 30–60s Sprechen clip (auto-stops at 60 seconds).
  Future<void> startSprechenRecording() async {
    if (state.isRecording || state.isGrading) {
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
          clearAudio: true,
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
            unawaited(stopSprechenRecording());
          }
        });
      },
      failure: (failure) {
        state = state.copyWith(errorMessage: failure.message);
      },
    );
  }

  Future<void> stopSprechenRecording() async {
    _recordingTicker?.cancel();
    if (!state.isRecording) {
      return;
    }
    state = state.copyWith(isRecording: false);
    final recorded = await ref
        .read(audioRecorderServiceProvider)
        .stopRecording();
    if (!ref.mounted) {
      return;
    }
    recorded.when(
      success: (audio) {
        state = state.copyWith(
          recordedAudio: audio,
          recordingSeconds: audio.durationSeconds,
        );
      },
      failure: (failure) {
        state = state.copyWith(errorMessage: failure.message);
      },
    );
  }

  /// Grades Sprechen, saves all 4 scores to SQLite, upserts weaknesses, and opens Summary.
  Future<void> submitSprechenAndFinish() async {
    final blueprint = state.blueprint;
    if (blueprint == null) {
      return;
    }
    if (state.recordedAudio == null &&
        state.sprechenFallbackText.trim().isEmpty) {
      state = state.copyWith(
        errorMessage: 'Record a voice response or enter text fallback first.',
      );
      return;
    }

    state = state.copyWith(isGrading: true, clearError: true);
    final curriculum =
        _curriculum ??
        _fallbackCurriculum(
          ref.read(preferencesServiceProvider).currentLektionNumber,
        );

    final sprechenResult = await ref
        .read(practiceAiServiceProvider)
        .gradeSprechen(
          curriculum: curriculum,
          promptDe: blueprint.sprechenPromptDe,
          audio: state.recordedAudio,
          textFallback: state.sprechenFallbackText.trim(),
        );
    if (!ref.mounted) {
      return;
    }

    final sprechenEval = sprechenResult.valueOrNull;
    if (sprechenEval == null) {
      state = state.copyWith(
        isGrading: false,
        errorMessage: sprechenResult.failureOrNull?.message,
      );
      return;
    }

    final lesenScore = ExamScoringService.scoreQuestions(
      questions: blueprint.lesenQuestions,
      selectedIndices: state.lesenAnswers,
    );
    final hoerenScore = ExamScoringService.scoreQuestions(
      questions: blueprint.hoerenQuestions,
      selectedIndices: state.hoerenAnswers,
    );
    final schreibenScore = state.schreibenEval?.score ?? 0;
    final sprechenScore = sprechenEval.score;

    final now = DateTime.now();
    final record = WeeklyExamRecord(
      date: AppDateUtils.formatIsoDate(now),
      upToLektion: curriculum.currentLektionNumber,
      lesenScore: lesenScore,
      hoerenScore: hoerenScore,
      schreibenScore: schreibenScore,
      sprechenScore: sprechenScore,
      detailsJson: jsonEncode(<String, Object?>{
        'schreiben_feedback_fa': state.schreibenEval?.feedbackFa,
        'schreiben_corrected_de': state.schreibenEval?.correctedDe,
        'sprechen_feedback_fa': sprechenEval.feedbackFa,
        'sprechen_transcript': sprechenEval.transcriptDe,
        'hoeren_replays': state.hoerenReplayCount,
      }),
    );

    final repo = ref.read(practiceRepositoryProvider);
    await repo.insertExam(record);

    final allWeaknesses = <DetectedWeakness>[
      ...?state.schreibenEval?.weaknesses,
      ...sprechenEval.weaknesses,
    ];
    if (allWeaknesses.isNotEmpty) {
      await repo.upsertWeaknesses(allWeaknesses, today: now);
    }

    ref.invalidate(recentExamsProvider);
    ref.invalidate(rankedWeaknessesProvider);
    ref.invalidate(analyticsDashboardProvider);

    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      isGrading: false,
      sprechenEval: sprechenEval,
      savedExam: record,
      stepIndex: 4,
    );
  }

  /// Duplicate-safely imports all missed vocabulary into Leitner Box 1.
  Future<Result<LeitnerImportResult>> importMissedVocabToLeitner() async {
    final result = await ref
        .read(practiceRepositoryProvider)
        .importSuggestedVocabToLeitner(
          state.allMissedVocab,
          today: DateTime.now(),
        );
    if (result.isSuccess) {
      ref.invalidate(vocabControllerProvider);
      ref.invalidate(todayDashboardProvider);
    }
    return result;
  }

  StudyCurriculumContext _fallbackCurriculum(int currentLektion) {
    return StudyCurriculumContext(
      activeBookTitle: 'Menschen A2.1',
      cefrLevel: 'A2.1',
      currentLektionNumber: currentLektion,
      grammarTopics: const <String>[],
      keyVocabulary: const <String>[],
      masteredPriorBooks: const <String>[],
    );
  }
}

/// Provider exposing the active 4-skill Mini-Goethe Weekly Exam session.
final weeklyExamControllerProvider =
    NotifierProvider<WeeklyExamController, WeeklyExamState>(
      WeeklyExamController.new,
    );
