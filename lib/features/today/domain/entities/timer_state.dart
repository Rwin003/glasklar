import '../../../../core/constants/app_constants.dart';
import 'study_session.dart';

/// Operating mode of the study timer on the Today hero card.
enum TimerMode {
  stopwatch('stopwatch', 'Stopwatch'),
  pomodoro('pomodoro', 'Pomodoro');

  const TimerMode(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static TimerMode fromStorageKey(String? key) {
    return TimerMode.values.firstWhere(
      (mode) => mode.storageKey == key,
      orElse: () => TimerMode.stopwatch,
    );
  }
}

/// Persisted snapshot enabling background-safe elapsed time reconstruction.
class TimerSnapshot {
  const TimerSnapshot({
    this.isRunning = false,
    this.startedAtUtc,
    this.accumulatedSeconds = 0,
    this.mode = TimerMode.stopwatch,
    this.pomodoroDurationMinutes = AppConstants.defaultPomodoroMinutes,
    this.category = StudyCategory.book,
  });

  /// Whether the timer is actively running against the wall clock.
  final bool isRunning;

  /// UTC timestamp recorded when the current running segment began.
  final DateTime? startedAtUtc;

  /// Seconds accumulated from earlier paused segments.
  final int accumulatedSeconds;

  /// Stopwatch or Pomodoro mode.
  final TimerMode mode;

  /// Target Pomodoro length in minutes.
  final int pomodoroDurationMinutes;

  /// Category assigned when the session is saved.
  final StudyCategory category;

  TimerSnapshot copyWith({
    bool? isRunning,
    DateTime? startedAtUtc,
    bool clearStartedAt = false,
    int? accumulatedSeconds,
    TimerMode? mode,
    int? pomodoroDurationMinutes,
    StudyCategory? category,
  }) {
    return TimerSnapshot(
      isRunning: isRunning ?? this.isRunning,
      startedAtUtc: clearStartedAt ? null : (startedAtUtc ?? this.startedAtUtc),
      accumulatedSeconds: accumulatedSeconds ?? this.accumulatedSeconds,
      mode: mode ?? this.mode,
      pomodoroDurationMinutes:
          pomodoroDurationMinutes ?? this.pomodoroDurationMinutes,
      category: category ?? this.category,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TimerSnapshot &&
            other.isRunning == isRunning &&
            other.startedAtUtc == startedAtUtc &&
            other.accumulatedSeconds == accumulatedSeconds &&
            other.mode == mode &&
            other.pomodoroDurationMinutes == pomodoroDurationMinutes &&
            other.category == category);
  }

  @override
  int get hashCode => Object.hash(
    isRunning,
    startedAtUtc,
    accumulatedSeconds,
    mode,
    pomodoroDurationMinutes,
    category,
  );
}

/// UI-ready view state derived from a [TimerSnapshot] and the current UTC clock.
class StudyTimerViewState {
  const StudyTimerViewState({
    required this.snapshot,
    required this.elapsedSeconds,
    required this.displaySeconds,
    required this.isPomodoroFinished,
  });

  final TimerSnapshot snapshot;

  /// Total elapsed study time in seconds across paused and running segments.
  final int elapsedSeconds;

  /// Seconds shown on the clock (elapsed for Stopwatch, remaining for Pomodoro).
  final int displaySeconds;

  /// Whether a Pomodoro countdown has reached `00:00`.
  final bool isPomodoroFinished;

  /// Whether the user has any recorded progress worth saving or resetting.
  bool get hasElapsedTime => elapsedSeconds > 0;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StudyTimerViewState &&
            other.snapshot == snapshot &&
            other.elapsedSeconds == elapsedSeconds &&
            other.displaySeconds == displaySeconds &&
            other.isPomodoroFinished == isPomodoroFinished);
  }

  @override
  int get hashCode =>
      Object.hash(snapshot, elapsedSeconds, displaySeconds, isPomodoroFinished);
}
