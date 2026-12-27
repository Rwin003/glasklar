import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Base dark canvas with subtle, static blurred radial gradient orbs behind [child].
///
/// Wrapping the ambient layer inside a [RepaintBoundary] ensures the static
/// gradients are rasterized once so frosted-glass surfaces scroll smoothly at 60fps.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});

  /// Foreground content rendered over the ambient Cosmic Purple backdrop.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const RepaintBoundary(
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  _AmbientOrb(
                    alignment: Alignment(-0.85, -0.82),
                    radius: 240,
                    color: AppColors.orbIndigo,
                    opacity: 0.14,
                  ),
                  _AmbientOrb(
                    alignment: Alignment(0.92, -0.18),
                    radius: 280,
                    color: AppColors.orbDeepIndigo,
                    opacity: 0.22,
                  ),
                  _AmbientOrb(
                    alignment: Alignment(-0.55, 0.88),
                    radius: 260,
                    color: AppColors.orbViolet,
                    opacity: 0.10,
                  ),
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({
    required this.alignment,
    required this.radius,
    required this.color,
    required this.opacity,
  });

  final Alignment alignment;
  final double radius;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[
              color.withValues(alpha: opacity),
              color.withValues(alpha: opacity * 0.35),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.48, 1.0],
          ),
        ),
      ),
    );
  }
}
