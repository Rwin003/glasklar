import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/glass_card.dart';
import '../controllers/analytics_controller.dart';
import '../widgets/analytics_charts.dart';

/// Secondary Analytics & Weakness Tracker screen launched from Today's top bar.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analyticsAsync = ref.watch(analyticsDashboardProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Analytics & Weaknesses')),
      body: AmbientBackground(
        child: SafeArea(
          child: analyticsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Failed to load analytics: $error')),
            data: (data) => ListView(
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: <Widget>[
                SkillRadarChartCard(
                  latest: data.latestSkills,
                  average: data.averageSkills,
                  hasExams: data.exams.isNotEmpty,
                ),
                const SizedBox(height: AppSpacing.lg),
                ExamTrendLineChartCard(exams: data.exams),
                const SizedBox(height: AppSpacing.lg),
                WeeklyStudyBarChartCard(days: data.weeklyStudy),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'WEAKNESS TRACKER',
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (data.weaknesses.isEmpty)
                  TranslucentListCard(
                    child: Text(
                      'No recurring weaknesses logged yet. Mistakes detected in AI Roleplay and Weekly Exams will appear here ranked by frequency.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  )
                else
                  ...data.weaknesses.map(
                    (weakness) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Dismissible(
                        key: ValueKey<int>(weakness.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: AppSpacing.lg),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.listCardRadius,
                            ),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: AppColors.success,
                          ),
                        ),
                        onDismissed: (_) {
                          ref
                              .read(analyticsDashboardProvider.notifier)
                              .resolveWeakness(weakness.id);
                        },
                        child: TranslucentListCard(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      weakness.tag,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Text(
                                    '${weakness.occurrenceCount}x',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: AppColors.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  TextButton(
                                    onPressed: () {
                                      ref
                                          .read(
                                            analyticsDashboardProvider.notifier,
                                          )
                                          .resolveWeakness(weakness.id);
                                    },
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.success,
                                      minimumSize: const Size(0, 30),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.sm,
                                      ),
                                    ),
                                    child: const Text(
                                      'Resolve',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              PersianText(
                                weakness.descriptionFa,
                                fontSize: 14,
                                color: AppColors.textPrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
