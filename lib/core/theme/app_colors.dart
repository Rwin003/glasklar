import 'package:material_ui/material_ui.dart';

/// Cosmic Purple + iOS Glassmorphism color tokens for DeutschFlow.
abstract final class AppColors {
  // Base canvas
  static const Color background = Color(0xFF0B0B0F);
  static const Color surfaceElevated = Color(0xFF12121A);
  static const Color glassSurface = Color(0xFF16161E);

  // Brand accents
  static const Color primaryAccent = Color(0xFF818CF8);
  static const Color secondaryAccent = Color(0xFFA78BFA);

  // Ambient glow orb stops
  static const Color orbIndigo = Color(0xFF818CF8);
  static const Color orbDeepIndigo = Color(0xFF312E81);
  static const Color orbViolet = Color(0xFFA78BFA);

  // Text hierarchy
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  // Fixed German grammatical article color coding
  static const Color articleDer = Color(0xFF60A5FA);
  static const Color articleDie = Color(0xFFF87171);
  static const Color articleDas = Color(0xFF34D399);

  // Semantic feedback
  static const Color success = Color(0xFF34D399);
  static const Color warning = Color(0xFFFBBF24);
  static const Color error = Color(0xFFF87171);

  /// Standard subtle glass border (`white` at 8% opacity).
  static Color get glassBorder => Colors.white.withValues(alpha: 0.08);

  /// Slightly stronger highlight border for active pills or focused fields.
  static Color get glassBorderStrong => Colors.white.withValues(alpha: 0.16);

  /// Translucent fill for hero frosted-glass surfaces (65% opacity).
  static Color get heroGlassFill => glassSurface.withValues(alpha: 0.65);

  /// Translucent fill for 60fps-safe scrolling list cards (68% opacity).
  static Color get listGlassFill => glassSurface.withValues(alpha: 0.68);
}
