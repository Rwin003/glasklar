import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/utils/date_utils.dart';
import '../../data/study_session_repository_impl.dart';
import '../../domain/entities/study_session.dart';
import '../../domain/entities/timer_state.dart';
import '../../domain/repositories/study_session_repository.dart';
import '../../domain/services/study_timer_calculator.dart';
import 'today_dashboard_controller.dart';

/// Repository provider for study sessions and Today dashboard queries.
final studySessionRepositoryProvider = Provider<StudySessionRepository>((ref) {
  return StudySessionRepositoryImpl(ref.watch(appDatabaseProvider));
});

/// Background-safe Study Timer controller supporting Stopwatch and Pomodoro modes.
///
/// Elapsed duration is persisted via UTC start timestamp in [PreferencesService]
/// so minimizing, suspending, or restarting the app never loses elapsed seconds.
class StudyTimerController extends Notifier<StudyTimerViewState> {
  Timer? _ticker;

  @override
  StudyTimerViewState build() {
    ref.onDispose(_stopTicker);

    final prefs = ref.read(preferencesServiceProvider);
    final startedAtMs = prefs.timerStartedAtMs;
    final snapshot = TimerSnapshot(
      isRunning: prefs.timerIsRunning,
      startedAtUtc: startedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(startedAtMs, isUtc: true),
      accumulatedSeconds: prefs.timerAccumulatedSeconds,
      mode: TimerMode.fromStorageKey(prefs.timerMode),
      pomodoroDurationMinutes: prefs.timerPomodoroMinutes,
      category: StudyCategory.fromStorageKey(prefs.timerCategory),
    );

    if (snapshot.isRunning) {
      _startTicker();
    }

    return StudyTimerCalculator.buildViewState(
      snapshot: snapshot,
      nowUtc: DateTime.now().toUtc(),
    );
  }

  /// Starts or resumes the timer from its persisted accumulated time.
  Future<void> start() async {
    if (state.snapshot.isRunning) {
      return;
    }
    unawaited(HapticFeedback.mediumImpact());
    final nowUtc = DateTime.now().toUtc();
    final updated = state.snapshot.copyWith(
      isRunning: true,
      startedAtUtc: nowUtc,
    );
    await _persistAndEmit(updated, nowUtc);
    _startTicker();
  }

  /// Pauses the running timer and folds elapsed seconds into [accumulatedSeconds].
  Future<void> pause() async {
    if (!state.snapshot.isRunning) {
      return;
    }
    unawaited(HapticFeedback.lightImpact());
    _stopTicker();
    final nowUtc = DateTime.now().toUtc();
    final elapsed = StudyTimerCalculator.computeElapsedSeconds(
      snapshot: state.snapshot,
      nowUtc: nowUtc,
    );
    final updated = state.snapshot.copyWith(
      isRunning: false,
      clearStartedAt: true,
      accumulatedSeconds: elapsed,
    );
    await _persistAndEmit(updated, nowUtc);
  }

  /// Clears elapsed time and stops the timer without saving a session.
  Future<void> reset() async {
    unawaited(HapticFeedback.selectionClick());
    _stopTicker();
    final nowUtc = DateTime.now().toUtc();
    final updated = state.snapshot.copyWith(
      isRunning: false,
      clearStartedAt: true,
      accumulatedSeconds: 0,
    );
    await _persistAndEmit(updated, nowUtc);
  }

  /// Switches between [TimerMode.stopwatch] and [TimerMode.pomodoro].
  Future<void> setMode(TimerMode mode) async {
    if (state.snapshot.mode == mode || state.snapshot.isRunning) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    final nowUtc = DateTime.now().toUtc();
    final updated = state.snapshot.copyWith(mode: mode, accumulatedSeconds: 0);
    await _persistAndEmit(updated, nowUtc);
  }

  /// Updates the study category tag assigned when saving the session.
  Future<void> setCategory(StudyCategory category) async {
    if (state.snapshot.category == category) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    final nowUtc = DateTime.now().toUtc();
    final updated = state.snapshot.copyWith(category: category);
    await _persistAndEmit(updated, nowUtc);
  }

  /// Updates the target Pomodoro duration in minutes when paused.
  Future<void> setPomodoroMinutes(int minutes) async {
    if (state.snapshot.isRunning ||
        state.snapshot.pomodoroDurationMinutes == minutes) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    final nowUtc = DateTime.now().toUtc();
    final updated = state.snapshot.copyWith(
      pomodoroDurationMinutes: minutes,
      accumulatedSeconds: 0,
    );
    await _persistAndEmit(updated, nowUtc);
  }

  /// Recomputes elapsed time against the wall clock (called on app resume).
  void syncWithClock() {
    final nowUtc = DateTime.now().toUtc();
    final next = StudyTimerCalculator.buildViewState(
      snapshot: state.snapshot,
      nowUtc: nowUtc,
    );
    state = next;
    if (next.snapshot.isRunning && next.isPomodoroFinished) {
      _stopTicker();
    }
  }

  /// Saves the elapsed study time into SQLite and resets the active timer.
  ///
  /// Returns the saved duration in seconds, or `0` if nothing was recorded.
  Future<int> finishAndSave() async {
    final nowUtc = DateTime.now().toUtc();
    final elapsed = StudyTimerCalculator.computeElapsedSeconds(
      snapshot: state.snapshot,
      nowUtc: nowUtc,
    );
    if (elapsed <= 0) {
      return 0;
    }

    unawaited(HapticFeedback.mediumImpact());
    _stopTicker();

    final localNow = nowUtc.toLocal();
    final startedAt = localNow.subtract(Duration(seconds: elapsed));
    final session = StudySession(
      date: AppDateUtils.formatIsoDate(localNow),
      startedAt: startedAt.toUtc(),
      durationSeconds: elapsed,
      category: state.snapshot.category,
    );

    final result = await ref
        .read(studySessionRepositoryProvider)
        .insertSession(session);

    final resetSnapshot = state.snapshot.copyWith(
      isRunning: false,
      clearStartedAt: true,
      accumulatedSeconds: 0,
    );
    await _persistAndEmit(resetSnapshot, nowUtc);

    if (result.isSuccess) {
      ref.invalidate(todayDashboardProvider);
      return elapsed;
    }
    return 0;
  }

  Future<void> _persistAndEmit(TimerSnapshot snapshot, DateTime nowUtc) async {
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.saveTimerSnapshot(
      isRunning: snapshot.isRunning,
      startedAtMs: snapshot.startedAtUtc?.millisecondsSinceEpoch,
      accumulatedSeconds: snapshot.accumulatedSeconds,
      mode: snapshot.mode.storageKey,
      pomodoroMinutes: snapshot.pomodoroDurationMinutes,
      category: snapshot.category.storageKey,
    );
    state = StudyTimerCalculator.buildViewState(
      snapshot: snapshot,
      nowUtc: nowUtc,
    );
  }

  void _startTicker() {
    _stopTicker();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      syncWithClock();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }
}

/// Riverpod provider exposing the background-safe study timer state.
final studyTimerControllerProvider =
    NotifierProvider<StudyTimerController, StudyTimerViewState>(
      StudyTimerController.new,
    );
