import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/german_article_helper.dart';
import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/article_badge.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/glass_confirm_dialog.dart';
import '../../../vocab/presentation/controllers/vocab_controller.dart';
import '../../domain/entities/book_entities.dart';
import '../controllers/book_controller.dart';

/// Detail view for a single Lektion showing grammar, roleplay, and vocab list.
class LektionDetailScreen extends ConsumerWidget {
  const LektionDetailScreen({
    required this.lektion,
    required this.isCurrentLektion,
    super.key,
  });

  final Lektion lektion;
  final bool isCurrentLektion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vocabAsync = ref.watch(lektionVocabProvider(lektion.id));
    final bookState = ref.watch(bookControllerProvider).value;
    final liveLektion =
        bookState?.lektions
            .where((item) => item.id == lektion.id)
            .firstOrNull ??
        lektion;
    final liveIsCurrent =
        (bookState?.currentLektionNumber ?? -1) == liveLektion.number;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text('Lektion ${liveLektion.number}'),
        actions: <Widget>[
          IconButton(
            tooltip: liveLektion.isCompleted
                ? 'Mark as in progress'
                : 'Mark as completed',
            icon: Icon(
              liveLektion.isCompleted
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline_rounded,
              color: liveLektion.isCompleted
                  ? AppColors.success
                  : AppColors.textSecondary,
            ),
            onPressed: () {
              unawaited(HapticFeedback.selectionClick());
              unawaited(
                ref
                    .read(bookControllerProvider.notifier)
                    .toggleLektionCompleted(liveLektion),
              );
            },
          ),
          IconButton(
            tooltip: 'Delete Lektion',
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.error,
            ),
            onPressed: () async {
              final confirmed = await showGlassConfirmDialog(
                context: context,
                title: 'Delete Lektion ${liveLektion.number}?',
                message:
                    'Are you sure you want to delete "Lektion ${liveLektion.number}: ${liveLektion.title}"? Your Leitner flashcards will stay safe.',
                confirmLabel: 'Delete',
              );
              if (!confirmed || !context.mounted) {
                return;
              }
              final result = await ref
                  .read(bookControllerProvider.notifier)
                  .deleteLektion(liveLektion.id);
              if (!context.mounted) {
                return;
              }
              result.when(
                success: (_) {
                  unawaited(HapticFeedback.mediumImpact());
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Deleted Lektion ${liveLektion.number}.'),
                    ),
                  );
                  Navigator.of(context).pop();
                },
                failure: (failure) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(failure.message)));
                },
              );
            },
          ),
        ],
      ),
      body: AmbientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            children: <Widget>[
              // Hero header
              GlassCard(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryAccent.withValues(
                              alpha: 0.16,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Lektion ${liveLektion.number}',
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.primaryAccent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (liveIsCurrent)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Current Lektion',
                              style: textTheme.labelSmall?.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        else
                          TextButton(
                            onPressed: () {
                              unawaited(HapticFeedback.selectionClick());
                              unawaited(
                                ref
                                    .read(bookControllerProvider.notifier)
                                    .setCurrentLektion(liveLektion.number),
                              );
                            },
                            child: const Text('Set as Current'),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    GermanText(
                      liveLektion.title,
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (liveLektion.grammarTopics.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'GRAMMAR TOPICS',
                        style: textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...liveLektion.grammarTopics.map(
                        (topic) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Icon(
                                  Icons.circle,
                                  size: 6,
                                  color: AppColors.secondaryAccent,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: GermanText(
                                  topic,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Roleplay scenario preview
              if (liveLektion.roleplayScenario.isNotEmpty) ...<Widget>[
                TranslucentListCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.record_voice_over_rounded,
                            size: 18,
                            color: AppColors.secondaryAccent,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            'Roleplay Scenario',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      GermanText(
                        liveLektion.roleplayScenario,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            ref.read(selectedTabProvider.notifier).select(2);
                          },
                          icon: const Icon(Icons.mic_rounded, size: 18),
                          label: const Text('Open Practice'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
              ],

              // Vocabulary section header + duplicate-safe bulk import CTA
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'LEKTION VOCABULARY',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.textSecondary,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${vocabAsync.value?.length ?? liveLektion.vocabCount} words',
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    unawaited(HapticFeedback.mediumImpact());
                    final result = await ref
                        .read(vocabControllerProvider.notifier)
                        .importLektionVocab(liveLektion.id);
                    if (!context.mounted) {
                      return;
                    }
                    result.when(
                      success: (imported) {
                        final msg = imported.addedCount == 0
                            ? 'All ${imported.skippedCount} words are already in Leitner.'
                            : imported.skippedCount == 0
                            ? 'Added ${imported.addedCount} cards to Leitner Box 1.'
                            : 'Added ${imported.addedCount} new cards to Box 1 (${imported.skippedCount} already in Leitner).';
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(msg)));
                      },
                      failure: (failure) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.message)),
                        );
                      },
                    );
                  },
                  icon: const Icon(Icons.library_add_rounded),
                  label: const Text('Import Lektion Vocab to Leitner Box 1'),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Color-coded vocabulary rows (60fps TranslucentListCard — no BackdropFilter)
              vocabAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) =>
                    Center(child: Text('Could not load vocabulary: $error')),
                data: (items) {
                  if (items.isEmpty) {
                    return TranslucentListCard(
                      child: Text(
                        'No vocabulary added for this Lektion yet.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: items.map((item) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _VocabRowCard(item: item),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _VocabRowCard extends ConsumerWidget {
  const _VocabRowCard({required this.item});

  final BookVocabItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final article = GermanArticle.tryParse(item.article);
    final textTheme = Theme.of(context).textTheme;

    return TranslucentListCard(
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
                  item.word,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: article?.color ?? AppColors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Listen in German',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.volume_up_rounded,
                  size: 20,
                  color: AppColors.primaryAccent,
                ),
                onPressed: () {
                  final speed = ref.read(preferencesServiceProvider).ttsSpeed;
                  unawaited(
                    ref
                        .read(ttsServiceProvider)
                        .speak(item.displayGerman, speed: speed),
                  );
                },
              ),
            ],
          ),
          if (item.plural != null && item.plural!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            GermanText(
              'Pl.: ${item.plural}',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (item.verbForms != null && item.verbForms!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            GermanText(
              item.verbForms!,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          PersianText(
            item.persianMeaning,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
          if (item.exampleDe != null && item.exampleDe!.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            GermanText(
              item.exampleDe!,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          if (item.exampleFa != null && item.exampleFa!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            PersianText(
              item.exampleFa!,
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }
}
