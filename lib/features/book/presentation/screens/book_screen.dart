import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/empty_state_view.dart';

/// Tab 2 — Curriculum browser (scheduled for Phase 2 implementation).
class BookScreen extends StatelessWidget {
  const BookScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      bottom: false,
      child: EmptyStateView(
        icon: Icons.menu_book_rounded,
        badgeText: 'PHASE 2',
        title: 'Menschen A2.1 Curriculum',
        subtitle: 'All 12 Lektions are seeded in SQLite. Phase 2 unlocks grammar summaries, color-coded vocabulary lists, and 1-tap Leitner import.',
      ),
    );
  }
}
