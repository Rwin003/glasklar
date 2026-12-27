import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Metadata for each tab in DeutschFlow's strict 4-tab navigation bar.
class GlassNavItem {
  const GlassNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Floating iOS-style frosted-glass bottom navigation bar with 4 top-level tabs.
class FloatingGlassNavBar extends StatelessWidget {
  const FloatingGlassNavBar({
    required this.currentIndex,
    required this.onTap,
    super.key,
  });

  /// Active tab index (`0 = Today`, `1 = Book`, `2 = Practice`, `3 = Vocab`).
  final int currentIndex;

  /// Callback invoked with the tapped tab index.
  final ValueChanged<int> onTap;

  /// The strictly enforced 4 primary navigation destinations.
  static const List<GlassNavItem> items = <GlassNavItem>[
    GlassNavItem(
      label: 'Today',
      icon: Icons.today_outlined,
      activeIcon: Icons.today_rounded,
    ),
    GlassNavItem(
      label: 'Book',
      icon: Icons.menu_book_outlined,
      activeIcon: Icons.menu_book_rounded,
    ),
    GlassNavItem(
      label: 'Practice',
      icon: Icons.record_voice_over_outlined,
      activeIcon: Icons.record_voice_over_rounded,
    ),
    GlassNavItem(
      label: 'Vocab',
      icon: Icons.style_outlined,
      activeIcon: Icons.style_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppSpacing.navRadius);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          0,
          AppSpacing.screenPadding,
          AppSpacing.md,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              height: 66,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.glassSurface.withValues(alpha: 0.72),
                borderRadius: radius,
                border: Border.all(color: AppColors.glassBorder),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: List<Widget>.generate(items.length, (index) {
                  final item = items[index];
                  final isSelected = index == currentIndex;
                  return Expanded(
                    child: _NavTabButton(
                      item: item,
                      isSelected: isSelected,
                      onPressed: () {
                        if (index != currentIndex) {
                          unawaited(HapticFeedback.selectionClick());
                        }
                        onTap(index);
                      },
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    required this.item,
    required this.isSelected,
    required this.onPressed,
  });

  final GlassNavItem item;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = isSelected
        ? AppColors.primaryAccent
        : AppColors.textSecondary;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryAccent.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              isSelected ? item.activeIcon : item.icon,
              size: 22,
              color: color,
            ),
            const SizedBox(height: 3),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
