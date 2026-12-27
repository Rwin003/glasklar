import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Text widget strictly isolated as left-to-right for German and Latin UI copy.
class GermanText extends StatelessWidget {
  const GermanText(
    this.data, {
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    super.key,
  });

  /// German or Latin string to render.
  final String data;

  /// Optional text style override.
  final TextStyle? style;

  /// Optional horizontal alignment.
  final TextAlign? textAlign;

  /// Optional line limit.
  final int? maxLines;

  /// Optional overflow behavior.
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        data,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}

/// Text widget strictly isolated as right-to-left using `Vazirmatn` for Persian text.
class PersianText extends StatelessWidget {
  const PersianText(
    this.data, {
    this.style,
    this.fontSize = 15,
    this.fontWeight = FontWeight.w400,
    this.color = AppColors.textPrimary,
    this.textAlign = TextAlign.right,
    this.maxLines,
    this.overflow,
    super.key,
  });

  /// Persian string (meanings, grammar notes, or AI feedback).
  final String data;

  /// Optional full style override; merges with `Vazirmatn` when omitted.
  final TextStyle? style;

  /// Font size applied when [style] is omitted.
  final double fontSize;

  /// Font weight applied when [style] is omitted.
  final FontWeight fontWeight;

  /// Text color applied when [style] is omitted.
  final Color color;

  /// Text alignment inside the RTL block.
  final TextAlign textAlign;

  /// Optional line limit.
  final int? maxLines;

  /// Optional overflow behavior.
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Text(
        data,
        style:
            style ??
            AppTypography.persianStyle(
              fontSize: fontSize,
              fontWeight: fontWeight,
              color: color,
            ),
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}
