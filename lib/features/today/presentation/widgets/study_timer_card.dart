import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/entities/study_session.dart';
import '../../domain/entities/timer_state.dart';
import '../controllers/study_timer_controller.dart';
import 'daily_goal_ring.dart';

/// Hero frosted-glass Study Timer card supporting Stopwatch and Pomodoro modes.
class StudyTimerCard extends ConsumerWidget {
  const StudyTimerCard({
    required this.todayLoggedSeconds,
    required this.dailyGoalMinutes,
    super.key,
  });

  final int todayLoggedSeconds;
  final int dailyGoalMinutes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timerState = ref.watch(studyTimerControllerProvider);
    final controller = ref.read(studyTimerControllerProvider.notifier);
    final snapshot = timerState.snapshot;

    final totalTodaySeconds = todayLoggedSeconds + timerState.elapsedSeconds;
    final goalTargetSeconds = dailyGoalMinutes * 60;
    final progress = goalTargetSeconds <= 0
        ? 0.0
        : (totalTodaySeconds / goalTargetSeconds).clamp(0.0, 1.0);

    return GlassCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Mode segmented toggle
          Row(
            children: <Widget>[
              Expanded(
                child: _ModeToggle(
                  selectedMode: snapshot.mode,
                  enabled: !snapshot.isRunning,
                  onSelected: controller.setMode,
                ),
              ),
              if (snapshot.mode == TimerMode.pomodoro &&
                  !snapshot.isRunning) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                _PomodoroPresetMenu(
                  minutes: snapshot.pomodoroDurationMinutes,
                  onSelected: controller.setPomodoroMinutes,
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          // Main clock + daily goal ring
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      timerState.isPomodoroFinished
                          ? 'Session complete!'
                          : (snapshot.isRunning
                                ? 'Focusing · ${snapshot.category.label}'
                                : 'Ready to study'),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: timerState.isPomodoroFinished
                            ? AppColors.success
                            : AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        AppDateUtils.formatDurationClock(
                          timerState.displaySeconds,
                        ),
                        style: AppTypography.tabularClockStyle(fontSize: 44),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              DailyGoalRing(
                progress: progress,
                centerLabel: AppDateUtils.formatMinutesShort(totalTodaySeconds),
                subtitleLabel: '/ ${dailyGoalMinutes}m',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Category chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: StudyCategory.values.map((category) {
                final isSelected = snapshot.category == category;
                return Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: ChoiceChip(
                    selected: isSelected,
                    showCheckmark: false,
                    avatar: Icon(
                      category.icon,
                      size: 16,
                      color: isSelected
                          ? AppColors.primaryAccent
                          : AppColors.textSecondary,
                    ),
                    label: Text(category.label),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                    backgroundColor: Colors.white.withValues(alpha: 0.04),
                    selectedColor: AppColors.primaryAccent.withValues(
                      alpha: 0.18,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.primaryAccent.withValues(alpha: 0.5)
                          : AppColors.glassBorder,
                    ),
                    onSelected: (_) => controller.setCategory(category),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          // Primary controls
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: snapshot.isRunning
                      ? controller.pause
                      : controller.start,
                  icon: Icon(
                    snapshot.isRunning
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    snapshot.isRunning
                        ? 'Pause'
                        : (timerState.hasElapsedTime ? 'Resume' : 'Start'),
                  ),
                ),
              ),
              if (timerState.hasElapsedTime) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await controller.finishAndSave();
                    if (saved > 0 && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Saved ${AppDateUtils.formatDurationClock(saved)} (${snapshot.category.label}).',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Save'),
                ),
                const SizedBox(width: AppSpacing.xs),
                IconButton(
                  tooltip: 'Reset timer',
                  onPressed: controller.reset,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({
    required this.selectedMode,
    required this.enabled,
    required this.onSelected,
  });

  final TimerMode selectedMode;
  final bool enabled;
  final ValueChanged<TimerMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        children: TimerMode.values.map((mode) {
          final isSelected = mode == selectedMode;
          return Expanded(
            child: GestureDetector(
              onTap: enabled ? () => onSelected(mode) : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primaryAccent.withValues(alpha: 0.22)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  mode.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PomodoroPresetMenu extends StatelessWidget {
  const _PomodoroPresetMenu({required this.minutes, required this.onSelected});

  final int minutes;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      initialValue: minutes,
      onSelected: onSelected,
      color: AppColors.surfaceElevated,
      itemBuilder: (context) => AppConstants.pomodoroPresets
          .map(
            (preset) =>
                PopupMenuItem<int>(value: preset, child: Text('$preset min')),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Text(
          '${minutes}m',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
