import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/glass_bottom_sheet.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/offline_status_banner.dart';
import '../../../../core/widgets/pinned_glass_header.dart';
import '../../../book/presentation/controllers/book_controller.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../domain/entities/roleplay_models.dart';
import '../../domain/entities/weekly_exam_models.dart';
import '../controllers/practice_providers.dart';
import 'roleplay_screen.dart';
import 'weekly_exam_screen.dart';

/// Tab 3 — AI Voice Roleplay & 4-Skill Mini-Goethe Weekly Exam hub.
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key});

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    final scrolled =
        _scrollController.hasClients && _scrollController.offset > 4;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  Future<void> _openScenarioPicker(BuildContext context) async {
    final bookState = ref.read(bookControllerProvider).value;
    final currentLektionNumber = bookState?.currentLektionNumber ?? 1;
    final activeLektion = bookState?.lektions
        .where((l) => l.number == currentLektionNumber)
        .firstOrNull;

    final scenarios = <RoleplayScenario>[
      if (activeLektion != null &&
          activeLektion.roleplayScenario.trim().isNotEmpty)
        RoleplayScenario(
          id: 'lektion_${activeLektion.id}',
          title: 'L${activeLektion.number}: ${activeLektion.title}',
          subtitle: 'Current Lektion speaking scenario',
          promptDe: activeLektion.roleplayScenario,
          isFromCurrentLektion: true,
        ),
      ...RoleplayScenario.everydayScenarios,
    ];

    await showGlassBottomSheet<void>(
      context: context,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          AppSpacing.sm,
          AppSpacing.screenPadding,
          AppSpacing.xl,
        ),
        children: <Widget>[
          Text(
            'Choose Roleplay Scenario',
            style: Theme.of(sheetContext).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.md),
          ...scenarios.map(
            (scenario) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: TranslucentListCard(
                onTap: () {
                  unawaited(HapticFeedback.selectionClick());
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RoleplayScreen(scenario: scenario),
                    ),
                  );
                },
                borderColor: scenario.isFromCurrentLektion
                    ? AppColors.primaryAccent.withValues(alpha: 0.45)
                    : AppColors.glassBorder,
                child: Row(
                  children: <Widget>[
                    Icon(
                      scenario.isFromCurrentLektion
                          ? Icons.menu_book_rounded
                          : Icons.chat_bubble_outline_rounded,
                      color: scenario.isFromCurrentLektion
                          ? AppColors.primaryAccent
                          : AppColors.secondaryAccent,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            scenario.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            scenario.subtitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasApiKey = ref.watch(hasApiKeyProvider).value ?? false;
    final recentExamsAsync = ref.watch(recentExamsProvider);
    final bookState = ref.watch(bookControllerProvider).value;
    final activeBookTitle = bookState?.activeBook?.title ?? 'Menschen A2.1';
    final currentLektion = bookState?.currentLektionNumber ?? 1;
    final headerClearance = PinnedGlassHeader.topClearance(context, 56);
    final textTheme = Theme.of(context).textTheme;

    return Stack(
      children: <Widget>[
        ListView(
          controller: _scrollController,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            headerClearance + AppSpacing.md,
            AppSpacing.screenPadding,
            AppSpacing.floatingNavClearance,
          ),
          children: <Widget>[
            if (!hasApiKey) ...<Widget>[
              OfflineStatusBanner(
                message: 'Add a Gemini API key in Settings to unlock AI voice roleplay & exams.',
                actionLabel: 'Settings',
                onAction: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            // Hero Card 1: AI Voice Roleplay
            GlassCard(
              onTap: () => _openScenarioPicker(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.primaryAccent.withValues(
                            alpha: 0.16,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.record_voice_over_rounded,
                          color: AppColors.primaryAccent,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'AI Voice Roleplay',
                              style: textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Native audio · Instant Persian feedback',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: AppColors.primaryAccent,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Practice natural German conversations tailored to $activeBookTitle (Lektion 1–$currentLektion) with voice recording or text fallback.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Hero Card 2: 4-Skill Weekly Exam (Mini-Goethe)
            GlassCard(
              onTap: () {
                unawaited(HapticFeedback.selectionClick());
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const WeeklyExamScreen(),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.secondaryAccent.withValues(
                            alpha: 0.16,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.fact_check_rounded,
                          color: AppColors.secondaryAccent,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Weekly Exam (Mini-Goethe)',
                              style: textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Lesen · Hören · Schreiben · Sprechen',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: AppColors.secondaryAccent,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$activeBookTitle · up to Lektion $currentLektion',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.secondaryAccent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Compact Recent Exam History
            Text(
              'RECENT EXAMS',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.textSecondary,
                letterSpacing: 1.0,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            recentExamsAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (_, _) => const SizedBox.shrink(),
              data: (exams) {
                if (exams.isEmpty) {
                  return TranslucentListCard(
                    child: Text(
                      'No exams completed yet. Start your first Mini-Goethe check above.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                }
                return Column(
                  children: exams
                      .map(
                        (exam) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: _ExamHistoryRow(exam: exam),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: PinnedGlassHeader(
            isScrolled: _isScrolled,
            child: Text(
              'Practice',
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExamHistoryRow extends StatelessWidget {
  const _ExamHistoryRow({required this.exam});

  final WeeklyExamRecord exam;

  @override
  Widget build(BuildContext context) {
    final avg = exam.averageScore.round();
    final badgeColor = avg >= 75
        ? AppColors.success
        : (avg >= 55 ? AppColors.warning : AppColors.error);

    return TranslucentListCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${exam.date} · up to L${exam.upToLektion}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'L ${exam.lesenScore}% · H ${exam.hoerenScore}% · Sch ${exam.schreibenScore}% · Sp ${exam.sprechenScore}%',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$avg%',
              style: TextStyle(fontWeight: FontWeight.w700, color: badgeColor),
            ),
          ),
        ],
      ),
    );
  }
}
