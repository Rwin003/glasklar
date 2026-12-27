import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/empty_state_view.dart';
import '../../../../core/widgets/offline_status_banner.dart';
import '../../../../core/widgets/pinned_glass_header.dart';
import '../../../settings/presentation/screens/settings_screen.dart';

/// Tab 3 — AI Voice Roleplay & 4-Skill Weekly Exam (scheduled for Phase 4).
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasApiKey = ref.watch(hasApiKeyProvider).value ?? false;
    final headerClearance = PinnedGlassHeader.topClearance(context, 56);

    return Stack(
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            headerClearance + AppSpacing.md,
            AppSpacing.screenPadding,
            AppSpacing.floatingNavClearance,
          ),
          child: Column(
            children: <Widget>[
              if (!hasApiKey)
                OfflineStatusBanner(
                  message:
                      'Add a Gemini API key in Settings to unlock AI practice.',
                  actionLabel: 'Settings',
                  onAction: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              const Expanded(
                child: EmptyStateView(
                  icon: Icons.record_voice_over_rounded,
                  badgeText: 'PHASE 4',
                  title: 'AI Roleplay & Mini-Goethe Exam',
                  subtitle: 'Practice natural A2 German conversations and take guided 4-skill exams (Lesen, Hören, Schreiben, Sprechen) with native audio feedback.',
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: PinnedGlassHeader(
            child: Text(
              'Practice',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
