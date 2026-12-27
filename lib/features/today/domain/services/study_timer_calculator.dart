import '../entities/timer_state.dart';

/// Pure, deterministic timing calculator for background-safe study sessions.
///
/// Elapsed duration is always reconstructed from persisted UTC timestamps rather
/// than relying on an in-memory tick counter, ensuring OS suspension or app
/// restarts never lose study time.
abstract final class StudyTimerCalculator {
  /// Computes total elapsed study seconds for [snapshot] at [nowUtc].
  ///
  /// Negative clock skew (for instance after manual device time adjustment) is
  /// safely clamped to zero delta.
  static int computeElapsedSeconds({
    required TimerSnapshot snapshot,
    required DateTime nowUtc,
  }) {
    final base = snapshot.accumulatedSeconds < 0
        ? 0
        : snapshot.accumulatedSeconds;
    final startedAt = snapshot.startedAtUtc;
    if (!snapshot.isRunning || startedAt == null) {
      return base;
    }
    final deltaSeconds = nowUtc.toUtc().difference(startedAt.toUtc()).inSeconds;
    return base + (deltaSeconds > 0 ? deltaSeconds : 0);
  }

  /// Computes the clock value displayed to the user at [nowUtc].
  ///
  /// - In [TimerMode.stopwatch], returns elapsed seconds.
  /// - In [TimerMode.pomodoro], returns remaining seconds clamped to `0`.
  static int computeDisplaySeconds({
    required TimerSnapshot snapshot,
    required DateTime nowUtc,
  }) {
    final elapsed = computeElapsedSeconds(snapshot: snapshot, nowUtc: nowUtc);
    if (snapshot.mode == TimerMode.stopwatch) {
      return elapsed;
    }
    final targetSeconds = snapshot.pomodoroDurationMinutes * 60;
    final remaining = targetSeconds - elapsed;
    return remaining > 0 ? remaining : 0;
  }

  /// Returns `true` when [snapshot] is in Pomodoro mode and has reached `00:00`.
  static bool isPomodoroCompleted({
    required TimerSnapshot snapshot,
    required DateTime nowUtc,
  }) {
    if (snapshot.mode != TimerMode.pomodoro) {
      return false;
    }
    return computeElapsedSeconds(snapshot: snapshot, nowUtc: nowUtc) >=
        snapshot.pomodoroDurationMinutes * 60;
  }

  /// Derives a complete [StudyTimerViewState] from [snapshot] and [nowUtc].
  static StudyTimerViewState buildViewState({
    required TimerSnapshot snapshot,
    required DateTime nowUtc,
  }) {
    final elapsed = computeElapsedSeconds(snapshot: snapshot, nowUtc: nowUtc);
    final display = computeDisplaySeconds(snapshot: snapshot, nowUtc: nowUtc);
    final finished = isPomodoroCompleted(snapshot: snapshot, nowUtc: nowUtc);
    return StudyTimerViewState(
      snapshot: snapshot,
      elapsedSeconds: elapsed,
      displaySeconds: display,
      isPomodoroFinished: finished,
    );
  }
}
