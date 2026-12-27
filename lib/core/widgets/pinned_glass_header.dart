import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Full-width iOS-style frosted-glass top header pinned over scrollable content.
///
/// Extends cleanly behind the system status bar via `MediaQuery.paddingOf(context).top`
/// so scrolling content glides underneath without clipping awkwardly beneath
/// the Android status bar.
class PinnedGlassHeader extends StatelessWidget {
  const PinnedGlassHeader({
    required this.child,
    this.isScrolled = false,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.screenPadding,
      AppSpacing.sm,
      AppSpacing.screenPadding,
      AppSpacing.md,
    ),
    super.key,
  });

  /// Header content displayed below the system status bar inset.
  final Widget child;

  /// Deepens the frosted fill and hairline divider once content scrolls beneath.
  final bool isScrolled;

  /// Inner padding below the system status bar inset.
  final EdgeInsetsGeometry padding;

  /// Convenience calculation for scrollable top padding below a pinned header.
  static double topClearance(BuildContext context, double bodyHeight) {
    return MediaQuery.paddingOf(context).top + bodyHeight;
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          padding: EdgeInsets.only(top: topInset),
          decoration: BoxDecoration(
            color: AppColors.background.withValues(
              alpha: isScrolled ? 0.78 : 0.48,
            ),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: isScrolled ? 0.10 : 0.04),
              ),
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
