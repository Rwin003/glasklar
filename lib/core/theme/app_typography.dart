import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// BiDi typography helpers combining `Inter` (LTR Latin/German) and `Vazirmatn` (RTL Persian).
abstract final class AppTypography {
  /// Controls whether Google Fonts are fetched at runtime.
  ///
  /// Set to `false` in widget tests to prevent HTTP requests and keep tests
  /// deterministic and offline-safe.
  static bool useGoogleFonts = true;

  /// Builds the base Latin/German [TextTheme] with crisp dark-mode contrast.
  static TextTheme latinTextTheme(TextTheme base) {
    final colored = base.apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    );
    if (!useGoogleFonts) {
      return colored;
    }
    return GoogleFonts.interTextTheme(colored);
  }

  /// Returns a [TextStyle] configured for RTL Persian meanings and grammar notes.
  static TextStyle persianStyle({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    double height = 1.65,
  }) {
    if (!useGoogleFonts) {
      return TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
      );
    }
    return GoogleFonts.vazirmatn(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  /// Monospace-aligned tabular clock style so digits never jitter while ticking.
  static TextStyle tabularClockStyle({
    double fontSize = 46,
    FontWeight fontWeight = FontWeight.w600,
    Color color = AppColors.textPrimary,
  }) {
    final baseStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: 1.2,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    if (!useGoogleFonts) {
      return baseStyle;
    }
    return GoogleFonts.inter(textStyle: baseStyle);
  }
}
