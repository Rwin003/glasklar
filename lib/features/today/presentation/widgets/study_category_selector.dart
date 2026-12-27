import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/entities/study_session.dart';

/// Single-row study category selector showing `Book`, `Vocab`, and a `More ›`
/// glass pill that opens a frosted-glass popover for `Speaking` and `Exam`.
class StudyCategorySelector extends StatefulWidget {
  const StudyCategorySelector({
    required this.selectedCategory,
    required this.onSelected,
    super.key,
  });

  final StudyCategory selectedCategory;
  final ValueChanged<StudyCategory> onSelected;

  @override
  State<StudyCategorySelector> createState() => _StudyCategorySelectorState();
}

class _StudyCategorySelectorState extends State<StudyCategorySelector> {
  final GlobalKey _moreButtonKey = GlobalKey();

  static const List<StudyCategory> _overflowCategories = <StudyCategory>[
    StudyCategory.speaking,
    StudyCategory.exam,
  ];

  bool get _isOverflowSelected =>
      widget.selectedCategory == StudyCategory.speaking ||
      widget.selectedCategory == StudyCategory.exam;

  Future<void> _openMoreMenu() async {
    unawaited(HapticFeedback.selectionClick());

    final renderObject = _moreButtonKey.currentContext?.findRenderObject();
    final box = renderObject is RenderBox ? renderObject : null;
    final screenSize = MediaQuery.sizeOf(context);
    final screenPadding = MediaQuery.paddingOf(context);

    const menuWidth = 190.0;
    const menuEstimatedHeight = 112.0;

    double left = screenSize.width - menuWidth - AppSpacing.screenPadding;
    double top = screenSize.height * 0.45;
    Alignment scaleAlignment = Alignment.topRight;

    if (box != null && box.hasSize) {
      final anchorOrigin = box.localToGlobal(Offset.zero);
      final anchorRight = anchorOrigin.dx + box.size.width;
      left = (anchorRight - menuWidth).clamp(
        AppSpacing.md,
        screenSize.width - menuWidth - AppSpacing.md,
      );

      final spaceBelow =
          screenSize.height -
          screenPadding.bottom -
          (anchorOrigin.dy + box.size.height);
      if (spaceBelow >= menuEstimatedHeight + AppSpacing.sm) {
        top = anchorOrigin.dy + box.size.height + AppSpacing.sm;
        scaleAlignment = Alignment.topRight;
      } else {
        top = (anchorOrigin.dy - menuEstimatedHeight - AppSpacing.sm).clamp(
          screenPadding.top + AppSpacing.md,
          screenSize.height - menuEstimatedHeight - AppSpacing.md,
        );
        scaleAlignment = Alignment.bottomRight;
      }
    }

    final chosen = await showGeneralDialog<StudyCategory>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close category menu',
      barrierColor: Colors.black.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, _) {
        return Stack(
          children: <Widget>[
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: _GlassOverflowPopover(
                categories: _overflowCategories,
                selectedCategory: widget.selectedCategory,
                onSelect: (category) {
                  Navigator.of(dialogContext).pop(category);
                },
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            alignment: scaleAlignment,
            child: child,
          ),
        );
      },
    );

    if (chosen != null && mounted) {
      unawaited(HapticFeedback.selectionClick());
      widget.onSelected(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBookSelected = widget.selectedCategory == StudyCategory.book;
    final isVocabSelected = widget.selectedCategory == StudyCategory.vocab;
    final isOverflowSelected = _isOverflowSelected;

    return Row(
      children: <Widget>[
        Expanded(
          child: _CategoryPill(
            icon: StudyCategory.book.icon,
            label: StudyCategory.book.label,
            isSelected: isBookSelected,
            onTap: () => widget.onSelected(StudyCategory.book),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _CategoryPill(
            icon: StudyCategory.vocab.icon,
            label: StudyCategory.vocab.label,
            isSelected: isVocabSelected,
            onTap: () => widget.onSelected(StudyCategory.vocab),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _CategoryPill(
            key: _moreButtonKey,
            icon: isOverflowSelected ? widget.selectedCategory.icon : null,
            label: isOverflowSelected ? widget.selectedCategory.label : 'More',
            trailingIcon: isOverflowSelected
                ? Icons.keyboard_arrow_down_rounded
                : Icons.chevron_right_rounded,
            isSelected: isOverflowSelected,
            onTap: _openMoreMenu,
          ),
        ),
      ],
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
    this.trailingIcon,
    super.key,
  });

  final IconData? icon;
  final String label;
  final IconData? trailingIcon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = isSelected
        ? AppColors.textPrimary
        : AppColors.textSecondary;
    final iconColor = isSelected
        ? AppColors.primaryAccent
        : AppColors.textSecondary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primaryAccent.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryAccent.withValues(alpha: 0.55)
                  : AppColors.glassBorder,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 15, color: iconColor),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: foreground,
                  ),
                ),
              ),
              if (trailingIcon != null) ...<Widget>[
                const SizedBox(width: 2),
                Icon(trailingIcon, size: 16, color: iconColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassOverflowPopover extends StatelessWidget {
  const _GlassOverflowPopover({
    required this.categories,
    required this.selectedCategory,
    required this.onSelect,
  });

  final List<StudyCategory> categories;
  final StudyCategory selectedCategory;
  final ValueChanged<StudyCategory> onSelect;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);

    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.glassSurface.withValues(alpha: 0.88),
              borderRadius: radius,
              border: Border.all(color: AppColors.glassBorderStrong),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.42),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < categories.length; i++) ...<Widget>[
                  _PopoverMenuItem(
                    category: categories[i],
                    isSelected: categories[i] == selectedCategory,
                    onTap: () => onSelect(categories[i]),
                  ),
                  if (i < categories.length - 1)
                    Divider(
                      height: 1,
                      indent: 14,
                      endIndent: 14,
                      color: AppColors.glassBorder,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PopoverMenuItem extends StatelessWidget {
  const _PopoverMenuItem({
    required this.category,
    required this.isSelected,
    required this.onTap,
  });

  final StudyCategory category;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              category.icon,
              size: 18,
              color: isSelected
                  ? AppColors.primaryAccent
                  : AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                category.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            if (isSelected)
              const Icon(
                Icons.check_rounded,
                size: 17,
                color: AppColors.primaryAccent,
              ),
          ],
        ),
      ),
    );
  }
}
