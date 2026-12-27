import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/empty_state_view.dart';

/// Tab 4 — Hybrid Dictionary & 5-Box Leitner SRS (scheduled for Phases 2 & 3).
class VocabScreen extends StatelessWidget {
  const VocabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      bottom: false,
      child: EmptyStateView(
        icon: Icons.style_rounded,
        badgeText: 'PHASES 2 & 3',
        title: 'Dictionary & 5-Box Leitner',
        subtitle: 'The FTS5 dictionary table and Leitner schema are ready. Phases 2 & 3 bring swipeable glass flashcards, TTS, and instant offline search.',
      ),
    );
  }
}
