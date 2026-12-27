import 'package:material_ui/material_ui.dart';

import '../utils/german_article_helper.dart';

/// Compact color-coded badge for German definite articles (`der` / `die` / `das`).
class ArticleBadge extends StatelessWidget {
  const ArticleBadge({required this.article, this.compact = false, super.key});

  /// The grammatical article to display.
  final GermanArticle article;

  /// Uses slightly tighter padding when placed inside dense rows.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 2 : 4,
        ),
        decoration: BoxDecoration(
          color: article.color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: article.color.withValues(alpha: 0.38)),
        ),
        child: Text(
          article.label,
          style: TextStyle(
            color: article.color,
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}
