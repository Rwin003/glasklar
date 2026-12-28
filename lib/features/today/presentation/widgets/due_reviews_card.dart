import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/glass_card.dart';

/// Compact card showing exact Leitner cards due today with a 1-tap launch button.
class DueReviewsCard extends StatelessWidget {
  const DueReviewsCard({
    required this.dueCount,
    required this.onStartReview,
    super.key,
  });

  final int dueCount;
  final VoidCallback onStartReview;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasDue = dueCount > 0;

    return TranslucentListCard(
      onTap: onStartReview,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md + 2,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: (hasDue ? AppColors.secondaryAccent : AppColors.success)
                  .withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (hasDue ? AppColors.secondaryAccent : AppColors.success)
                    .withValues(alpha: 0.3),
              ),
            ),
            child: Icon(
              hasDue ? Icons.style_rounded : Icons.check_circle_outline_rounded,
              color: hasDue ? AppColors.secondaryAccent : AppColors.success,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  hasDue ? '$dueCount cards due today' : 'All caught up',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasDue
                      ? '5-box Leitner review ready'
                      : 'Add vocabulary from your Lektion',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          TextButton(
            onPressed: onStartReview,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primaryAccent,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            ),
            child: Text(
              hasDue ? 'Start Review' : 'Open Vocab',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
