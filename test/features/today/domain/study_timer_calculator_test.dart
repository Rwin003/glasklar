import 'package:deutschflow/core/utils/date_utils.dart';
import 'package:deutschflow/features/today/domain/entities/timer_state.dart';
import 'package:deutschflow/features/today/domain/services/study_timer_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StudyTimerCalculator', () {
    test('reconstructs elapsed seconds across background suspension', () {
      final startedAt = DateTime.utc(2026, 12, 27, 10, 0, 0);
      final resumedAt = DateTime.utc(2026, 12, 27, 10, 12, 35);
      final snapshot = TimerSnapshot(
        isRunning: true,
        startedAtUtc: startedAt,
        accumulatedSeconds: 120,
        mode: TimerMode.stopwatch,
      );

      final elapsed = StudyTimerCalculator.computeElapsedSeconds(
        snapshot: snapshot,
        nowUtc: resumedAt,
      );
      expect(elapsed, 120 + (12 * 60 + 35));
    });

    test('ignores current clock when paused', () {
      final snapshot = TimerSnapshot(
        isRunning: false,
        startedAtUtc: DateTime.utc(2026, 12, 27, 10, 0, 0),
        accumulatedSeconds: 300,
      );

      final elapsed = StudyTimerCalculator.computeElapsedSeconds(
        snapshot: snapshot,
        nowUtc: DateTime.utc(2026, 12, 27, 14, 0, 0),
      );
      expect(elapsed, 300);
    });

    test('clamps negative clock skew safely to zero delta', () {
      final snapshot = TimerSnapshot(
        isRunning: true,
        startedAtUtc: DateTime.utc(2026, 12, 27, 12, 0, 0),
        accumulatedSeconds: 45,
      );

      final elapsed = StudyTimerCalculator.computeElapsedSeconds(
        snapshot: snapshot,
        nowUtc: DateTime.utc(2026, 12, 27, 11, 55, 0),
      );
      expect(elapsed, 45);
    });

    test('computes Pomodoro countdown and clamps at zero on completion', () {
      final startedAt = DateTime.utc(2026, 12, 27, 9, 0, 0);
      final snapshot = TimerSnapshot(
        isRunning: true,
        startedAtUtc: startedAt,
        mode: TimerMode.pomodoro,
        pomodoroDurationMinutes: 25,
      );

      final midView = StudyTimerCalculator.buildViewState(
        snapshot: snapshot,
        nowUtc: startedAt.add(const Duration(minutes: 10)),
      );
      expect(midView.elapsedSeconds, 600);
      expect(midView.displaySeconds, 900);
      expect(midView.isPomodoroFinished, isFalse);

      final doneView = StudyTimerCalculator.buildViewState(
        snapshot: snapshot,
        nowUtc: startedAt.add(const Duration(minutes: 30)),
      );
      expect(doneView.elapsedSeconds, 1800);
      expect(doneView.displaySeconds, 0);
      expect(doneView.isPomodoroFinished, isTrue);
    });
  });

  group('AppDateUtils.calculateStudyStreak', () {
    final today = DateTime(2026, 12, 27);

    test('returns 0 when no study dates exist', () {
      expect(
        AppDateUtils.calculateStudyStreak(
          studyDateKeys: const <String>{},
          today: today,
        ),
        0,
      );
    });

    test('counts consecutive days ending today', () {
      final streak = AppDateUtils.calculateStudyStreak(
        studyDateKeys: const <String>{
          '2026-12-27',
          '2026-12-26',
          '2026-12-25',
          '2026-12-23',
        },
        today: today,
      );
      expect(streak, 3);
    });

    test('keeps streak active when yesterday is logged but not yet today', () {
      final streak = AppDateUtils.calculateStudyStreak(
        studyDateKeys: const <String>{'2026-12-26', '2026-12-25'},
        today: today,
      );
      expect(streak, 2);
    });

    test('returns 0 when last study date was two or more days ago', () {
      final streak = AppDateUtils.calculateStudyStreak(
        studyDateKeys: const <String>{'2026-12-25', '2026-12-24'},
        today: today,
      );
      expect(streak, 0);
    });

    test('formats clock and compact durations cleanly', () {
      expect(AppDateUtils.formatDurationClock(125), '02:05');
      expect(AppDateUtils.formatDurationClock(3661), '01:01:01');
      expect(AppDateUtils.formatMinutesShort(4500), '1h 15m');
      expect(AppDateUtils.formatMinutesShort(1500), '25m');
    });
  });
}
