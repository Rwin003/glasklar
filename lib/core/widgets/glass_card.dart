import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Frosted-glass hero card using [BackdropFilter].
///
/// **60fps performance rule:** Use [GlassCard] ONLY for hero cards, floating
/// navigation bars, modals, and bottom sheets. For rows inside scrolling lists,
/// use [TranslucentListCard] instead to avoid expensive per-row blur passes.
class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
    this.borderRadius = AppSpacing.cardRadius,
    this.blurSigma = 16,
    this.backgroundColor,
    this.borderColor,
    this.onTap,
    super.key,
  });

  /// Content displayed inside the frosted surface.
  final Widget child;

  /// Internal padding around [child].
  final EdgeInsetsGeometry padding;

  /// Corner radius matching the glass design tokens (`20–24px`).
  final double borderRadius;

  /// Gaussian blur sigma applied behind this card.
  final double blurSigma;

  /// Optional fill override; defaults to [AppColors.heroGlassFill].
  final Color? backgroundColor;

  /// Optional border override; defaults to [AppColors.glassBorder].
  final Color? borderColor;

  /// Optional tap callback wrapping the card with a clipped ripple effect.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.heroGlassFill,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? AppColors.glassBorder),
      ),
      child: child,
    );

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: onTap == null
            ? content
            : Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: radius,
                  child: content,
                ),
              ),
      ),
    );
  }
}

/// Lightweight 60fps-safe translucent card WITHOUT [BackdropFilter].
///
/// Mirrors the visual border and tint of [GlassCard] so scrolling lists stay
/// cohesive while avoiding GPU overdraw on Android devices.
class TranslucentListCard extends StatelessWidget {
  const TranslucentListCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.borderRadius = AppSpacing.listCardRadius,
    this.backgroundColor,
    this.borderColor,
    this.onTap,
    super.key,
  });

  /// Content displayed inside the translucent surface.
  final Widget child;

  /// Internal padding around [child].
  final EdgeInsetsGeometry padding;

  /// Corner radius (`20px` by default).
  final double borderRadius;

  /// Optional fill override; defaults to [AppColors.listGlassFill].
  final Color? backgroundColor;

  /// Optional border override; defaults to [AppColors.glassBorder].
  final Color? borderColor;

  /// Optional tap handler.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: backgroundColor ?? AppColors.listGlassFill,
      borderRadius: radius,
      border: Border.all(color: borderColor ?? AppColors.glassBorder),
    );

    if (onTap == null) {
      return Container(padding: padding, decoration: decoration, child: child);
    }

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: decoration,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
