import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/book/presentation/screens/book_screen.dart';
import '../../features/practice/presentation/screens/practice_screen.dart';
import '../../features/today/presentation/screens/today_screen.dart';
import '../../features/vocab/presentation/screens/vocab_screen.dart';
import '../providers/core_providers.dart';
import 'ambient_background.dart';
import 'floating_glass_nav_bar.dart';

/// Root 4-tab navigation shell overlaid with the floating frosted-glass nav bar.
class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  static const List<Widget> _tabs = <Widget>[
    TodayScreen(),
    BookScreen(),
    PracticeScreen(),
    VocabScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(selectedTabProvider);

    return Scaffold(
      extendBody: true,
      body: AmbientBackground(
        child: Stack(
          children: <Widget>[
            IndexedStack(index: currentIndex, children: _tabs),
            Align(
              alignment: Alignment.bottomCenter,
              child: FloatingGlassNavBar(
                currentIndex: currentIndex,
                onTap: (index) {
                  ref.read(selectedTabProvider.notifier).select(index);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
