import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Grammatical German definite articles with fixed color coding across the app.
enum GermanArticle {
  /// Masculine (`der`) — soft blue.
  der('der', AppColors.articleDer),

  /// Feminine (`die`) — soft coral red.
  die('die', AppColors.articleDie),

  /// Neuter (`das`) — soft emerald.
  das('das', AppColors.articleDas);

  const GermanArticle(this.label, this.color);

  /// Lowercase German article string.
  final String label;

  /// Fixed semantic color used consistently across Book, Vocab, and Practice.
  final Color color;

  /// Parses a raw article string case-insensitively, returning `null` if unknown.
  static GermanArticle? tryParse(String? raw) {
    if (raw == null) {
      return null;
    }
    return switch (raw.trim().toLowerCase()) {
      'der' => GermanArticle.der,
      'die' => GermanArticle.die,
      'das' => GermanArticle.das,
      _ => null,
    };
  }
}
