import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/widgets/offline_status_banner.dart';
import '../../../../core/widgets/pinned_glass_header.dart';
import '../../../analytics/presentation/screens/analytics_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../controllers/study_timer_controller.dart';
import '../controllers/today_dashboard_controller.dart';
import '../widgets/due_reviews_card.dart';
import '../widgets/quick_resume_card.dart';
import '../widgets/study_timer_card.dart';

/// Tab 1 — Daily focus dashboard with hero Study Timer, Due Reviews, and Resume.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onScroll() {
    final scrolled =
        _scrollController.hasClients && _scrollController.offset > 4;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(studyTimerControllerProvider.notifier).syncWithClock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(todayDashboardProvider);
    final hasApiKey = ref.watch(hasApiKeyProvider).value ?? true;
    final greeting = AppDateUtils.germanGreeting(DateTime.now());
    final headerClearance = PinnedGlassHeader.topClearance(context, 68);

    return Stack(
      children: <Widget>[
        RefreshIndicator(
          edgeOffset: headerClearance,
          color: AppColors.primaryAccent,
          backgroundColor: AppColors.surfaceElevated,
          onRefresh: () async {
            ref.invalidate(todayDashboardProvider);
            await ref.read(todayDashboardProvider.future);
          },
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screenPadding,
              headerClearance + AppSpacing.sm,
              AppSpacing.screenPadding,
              AppSpacing.floatingNavClearance - 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!hasApiKey) ...<Widget>[
                  OfflineStatusBanner(
                    message: 'Offline mode active. Add a Gemini key for AI practice.',
                    actionLabel: 'Settings',
                    onAction: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                // Primary focus 1: Hero Study Timer Card
                StudyTimerCard(
                  todayLoggedSeconds:
                      dashboardAsync.value?.todayLoggedSeconds ?? 0,
                  dailyGoalMinutes:
                      dashboardAsync.value?.dailyGoalMinutes ??
                      ref.read(preferencesServiceProvider).dailyGoalMinutes,
                ),
                const SizedBox(height: AppSpacing.md),
                // Primary focus 2: Due Leitner Reviews Card
                DueReviewsCard(
                  dueCount: dashboardAsync.value?.dueLeitnerCount ?? 0,
                  onStartReview: () {
                    ref.read(selectedTabProvider.notifier).select(3);
                  },
                ),
                const SizedBox(height: 10),
                // Primary focus 3: Quick Resume Active Book & Lektion
                dashboardAsync.when(
                  data: (data) => QuickResumeCard(
                    summary: data.activeBook,
                    onResume: () {
                      ref.read(selectedTabProvider.notifier).select(1);
                    },
                  ),
                  loading: () => const _QuickResumeSkeleton(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: PinnedGlassHeader(
            isScrolled: _isScrolled,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        greeting,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      _StreakBadge(days: dashboardAsync.value?.streakDays ?? 0),
                    ],
                  ),
                ),
                _TopBarIconButton(
                  tooltip: 'Analytics & Weaknesses',
                  icon: Icons.bar_chart_rounded,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AnalyticsScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                _TopBarIconButton(
                  tooltip: 'Settings',
                  icon: Icons.settings_outlined,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StreakBadge extends StatelessWidget {
  const _StreakBadge({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final label = days == 1 ? '1 day streak' : '$days day streak';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2.5),
      decoration: BoxDecoration(
        color: AppColors.primaryAccent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.primaryAccent.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(
            Icons.local_fire_department_rounded,
            size: 14,
            color: AppColors.warning,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBarIconButton extends StatelessWidget {
  const _TopBarIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.glassSurface.withValues(alpha: 0.65),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 21, color: AppColors.textPrimary),
        onPressed: onPressed,
      ),
    );
  }
}

class _QuickResumeSkeleton extends StatelessWidget {
  const _QuickResumeSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 92,
      decoration: BoxDecoration(
        color: AppColors.listGlassFill,
        borderRadius: BorderRadius.circular(AppSpacing.listCardRadius),
        border: Border.all(color: AppColors.glassBorder),
      ),
    );
  }
}
