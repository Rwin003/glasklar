import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/empty_state_view.dart';

/// Secondary Analytics & Weakness Tracker screen (scheduled for Phase 4).
class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Analytics & Weaknesses')),
      body: const AmbientBackground(
        child: SafeArea(
          child: EmptyStateView(
            icon: Icons.radar_rounded,
            badgeText: 'PHASE 4',
            title: '4-Skill Analytics & Weaknesses',
            subtitle: 'Radar & line charts, weekly study breakdowns, and ranked Persian grammar tips from your Roleplay and Exams arrive in Phase 4.',
          ),
        ),
      ),
    );
  }
}
