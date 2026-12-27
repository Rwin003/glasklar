import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'glass_card.dart';

/// Non-intrusive banner displayed when AI features are unconfigured or offline.
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({
    required this.message,
    this.actionLabel,
    this.onAction,
    this.icon = Icons.cloud_off_rounded,
    super.key,
  });

  /// Concise explanation of why AI features are unavailable.
  final String message;

  /// Optional short action button label (for example, `Configure`).
  final String? actionLabel;

  /// Optional callback invoked when the action button is tapped.
  final VoidCallback? onAction;

  /// Leading status icon.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return TranslucentListCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      borderRadius: AppSpacing.chipRadius + 4,
      backgroundColor: AppColors.warning.withValues(alpha: 0.08),
      borderColor: AppColors.warning.withValues(alpha: 0.25),
      child: Row(
        children: <Widget>[
          Icon(icon, color: AppColors.warning, size: 20),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.textPrimary, height: 1.35),
            ),
          ),
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.warning,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                minimumSize: const Size(0, 36),
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
