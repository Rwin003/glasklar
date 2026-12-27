import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/german_article_helper.dart';
import '../../../../core/widgets/article_badge.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/glass_bottom_sheet.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/offline_status_banner.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../domain/entities/dictionary_entry.dart';
import '../controllers/dictionary_controller.dart';

/// Displays instant FTS5 dictionary search results and the Gemini Deep Lookup CTA.
class DictionaryResultsView extends ConsumerWidget {
  const DictionaryResultsView({required this.state, super.key});

  final DictionarySearchState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(dictionaryControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (state.isOfflineNoKey) ...<Widget>[
          OfflineStatusBanner(
            message: 'Add a Gemini API key in Settings to use AI Deep Lookup.',
            actionLabel: 'Settings',
            onAction: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
        ] else if (state.aiErrorMessage != null) ...<Widget>[
          TranslucentListCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            borderColor: AppColors.error.withValues(alpha: 0.4),
            backgroundColor: AppColors.error.withValues(alpha: 0.08),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.error,
                  size: 18,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    state.aiErrorMessage!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (state.isSearching)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
          )
        else if (state.results.isEmpty && state.hasSearched) ...<Widget>[
          GlassCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 32,
                  color: AppColors.secondaryAccent,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Not in offline dictionary yet',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Ask Gemini AI for "${state.query.trim()}" with article, plural/verb forms, Persian meaning & example. It will auto-cache offline.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: state.isAiLoading
                        ? null
                        : () => _runLookup(context, controller),
                    icon: state.isAiLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(
                      state.isAiLoading ? 'Looking up...' : 'AI Deep Lookup',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              '${state.results.length} offline result${state.results.length == 1 ? '' : 's'}',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ...state.results.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _DictionaryResultRow(
                entry: entry,
                onTap: () => _showEntryDetailSheet(context, ref, entry),
                onAddToLeitner: () => _addToLeitner(context, controller, entry),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: state.isAiLoading
                ? null
                : () => _runLookup(context, controller),
            icon: state.isAiLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_rounded, size: 17),
            label: Text(
              state.isAiLoading
                  ? 'Asking Gemini AI...'
                  : 'AI Deep Lookup for "${state.query.trim()}"',
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _runLookup(
    BuildContext context,
    DictionaryController controller,
  ) async {
    unawaited(HapticFeedback.selectionClick());
    final result = await controller.runAiDeepLookup();
    if (!context.mounted) {
      return;
    }
    if (result.isSuccess) {
      final entry = result.valueOrNull!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cached "${entry.displayGerman}" for future offline lookups.',
          ),
        ),
      );
    }
  }

  Future<void> _addToLeitner(
    BuildContext context,
    DictionaryController controller,
    DictionaryEntry entry,
  ) async {
    unawaited(HapticFeedback.mediumImpact());
    final result = await controller.addToLeitner(entry);
    if (!context.mounted) {
      return;
    }
    result.when(
      success: (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added "${entry.displayGerman}" to Leitner Box 1.'),
          ),
        );
      },
      failure: (failure) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      },
    );
  }

  Future<void> _showEntryDetailSheet(
    BuildContext context,
    WidgetRef ref,
    DictionaryEntry entry,
  ) async {
    final article = GermanArticle.tryParse(entry.article);
    final controller = ref.read(dictionaryControllerProvider.notifier);

    await showGlassBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            AppSpacing.sm,
            AppSpacing.screenPadding,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (article != null) ...<Widget>[
                    ArticleBadge(article: article),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: GermanText(
                      entry.word,
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: article?.color ?? AppColors.textPrimary,
                      ),
                    ),
                  ),
                  _SourceBadge(source: entry.source),
                ],
              ),
              if (entry.plural != null && entry.plural!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                GermanText(
                  'Plural: ${entry.plural}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (entry.verbForms != null &&
                  entry.verbForms!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                GermanText(
                  entry.verbForms!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const Divider(height: AppSpacing.xl),
              PersianText(
                entry.persianMeaning,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
              if (entry.exampleDe != null &&
                  entry.exampleDe!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                GermanText(
                  entry.exampleDe!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    height: 1.45,
                  ),
                ),
              ],
              if (entry.exampleFa != null &&
                  entry.exampleFa!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                PersianText(
                  entry.exampleFa!,
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () {
                      final speed = ref
                          .read(preferencesServiceProvider)
                          .ttsSpeed;
                      unawaited(
                        ref
                            .read(ttsServiceProvider)
                            .speak(entry.displayGerman, speed: speed),
                      );
                    },
                    icon: const Icon(Icons.volume_up_rounded),
                    label: const Text('Speak'),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await _addToLeitner(context, controller, entry);
                      },
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add to Leitner'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DictionaryResultRow extends ConsumerWidget {
  const _DictionaryResultRow({
    required this.entry,
    required this.onTap,
    required this.onAddToLeitner,
  });

  final DictionaryEntry entry;
  final VoidCallback onTap;
  final VoidCallback onAddToLeitner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final article = GermanArticle.tryParse(entry.article);
    final textTheme = Theme.of(context).textTheme;

    return TranslucentListCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (article != null) ...<Widget>[
                ArticleBadge(article: article, compact: true),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: GermanText(
                  entry.word,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: article?.color ?? AppColors.textPrimary,
                  ),
                ),
              ),
              _SourceBadge(source: entry.source),
              const SizedBox(width: 2),
              IconButton(
                tooltip: 'Listen in German',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.volume_up_rounded,
                  size: 19,
                  color: AppColors.primaryAccent,
                ),
                onPressed: () {
                  final speed = ref.read(preferencesServiceProvider).ttsSpeed;
                  unawaited(
                    ref
                        .read(ttsServiceProvider)
                        .speak(entry.displayGerman, speed: speed),
                  );
                },
              ),
            ],
          ),
          if (entry.plural != null && entry.plural!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            GermanText(
              'Pl.: ${entry.plural}',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ] else if (entry.verbForms != null &&
              entry.verbForms!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            GermanText(
              entry.verbForms!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: PersianText(
                  entry.persianMeaning,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              TextButton.icon(
                onPressed: onAddToLeitner,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text(
                  'Leitner',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.source});

  final DictionarySource source;

  @override
  Widget build(BuildContext context) {
    final color = switch (source) {
      DictionarySource.aiCache => AppColors.secondaryAccent,
      DictionarySource.imported => AppColors.success,
      DictionarySource.starter => AppColors.textMuted,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        source.badgeLabel,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
