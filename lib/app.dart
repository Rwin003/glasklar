import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/constants/app_constants.dart';
import 'core/providers/core_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/main_shell.dart';
import 'features/onboarding/presentation/screens/onboarding_screen.dart';

/// Root Material 3 application widget switching between Onboarding and [MainShell].
class DeutschFlowApp extends ConsumerWidget {
  const DeutschFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onboardingCompleted = ref.watch(onboardingCompletedProvider);

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: ThemeMode.dark,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: onboardingCompleted
            ? const MainShell(key: ValueKey<String>('main-shell'))
            : const OnboardingScreen(key: ValueKey<String>('onboarding')),
      ),
    );
  }
}
