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
import '../../../../core/widgets/empty_state_view.dart';
import '../../../../core/widgets/glass_bottom_sheet.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/pinned_glass_header.dart';
import '../../../book/domain/entities/book_entities.dart';
import '../../../book/presentation/controllers/book_controller.dart';
import '../../domain/entities/leitner_card.dart';
import '../controllers/dictionary_controller.dart';
import '../controllers/vocab_controller.dart';
import '../widgets/dictionary_results_view.dart';
import 'leitner_review_screen.dart';

/// Tab 4 — Offline 5-Box Leitner SRS dashboard (with top slot reserved for Phase 3 Dictionary).
class VocabScreen extends ConsumerStatefulWidget {
  const VocabScreen({super.key});

  @override
  ConsumerState<VocabScreen> createState() => _VocabScreenState();
}

class _VocabScreenState extends ConsumerState<VocabScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    final scrolled =
        _scrollController.hasClients && _scrollController.offset > 4;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vocabAsync = ref.watch(vocabControllerProvider);
    final dictionaryState = ref.watch(dictionaryControllerProvider);
    final dictionaryController = ref.read(
      dictionaryControllerProvider.notifier,
    );
    final bookState = ref.watch(bookControllerProvider).value;
    final books = bookState?.books ?? <Book>[];
    final activeBookLektions = bookState?.lektions ?? <Lektion>[];
    final textTheme = Theme.of(context).textTheme;
    final headerClearance = PinnedGlassHeader.topClearance(context, 70);

    return vocabAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) =>
          Center(child: Text('Failed to load vocabulary: $error')),
      data: (state) {
        final controller = ref.read(vocabControllerProvider.notifier);

        return Stack(
          children: <Widget>[
            ListView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                headerClearance + AppSpacing.md,
                AppSpacing.screenPadding,
                AppSpacing.floatingNavClearance,
              ),
              children: dictionaryState.isActive
                  ? <Widget>[DictionaryResultsView(state: dictionaryState)]
                  : <Widget>[
                      // 5-Box Leitner Hero Dashboard
                      GlassCard(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        '5-Box Leitner SRS',
                                        style: textTheme.titleLarge?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${state.totalDue} due today · ${state.totalCards} total cards',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Add custom card',
                                  onPressed: () =>
                                      _showCardEditorSheet(context, ref),
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                    color: AppColors.primaryAccent,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Row(
                              children: state.boxes.map((box) {
                                final isSelected = state.filter.box == box.box;
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: box.box == 5 ? 0 : AppSpacing.sm,
                                    ),
                                    child: _LeitnerBoxTile(
                                      summary: box,
                                      isSelected: isSelected,
                                      onTap: () {
                                        unawaited(
                                          HapticFeedback.selectionClick(),
                                        );
                                        controller.setBoxFilter(
                                          isSelected ? null : box.box,
                                        );
                                      },
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: state.totalDue > 0
                                    ? () async {
                                        final dueCards = await controller
                                            .loadDueCards(
                                              box: state.filter.box,
                                            );
                                        if (!context.mounted) {
                                          return;
                                        }
                                        if (dueCards.isEmpty) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'No due cards in the selected box.',
                                                  ),
                                                ),
                                              );
                                          return;
                                        }
                                        await Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => LeitnerReviewScreen(
                                              initialCards: dueCards,
                                            ),
                                          ),
                                        );
                                      }
                                    : null,
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  state.filter.box != null
                                      ? 'Review Box ${state.filter.box}'
                                      : 'Start Due Review (${state.totalDue})',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Compact filter chips (Book / Lektion / Box / Reset)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            ChoiceChip(
                              selected:
                                  state.filter.bookId == null &&
                                  state.filter.box == null &&
                                  state.filter.lektionId == null,
                              showCheckmark: false,
                              label: const Text('All Cards'),
                              onSelected: (_) => controller.clearFilters(),
                            ),
                            ...books.map((book) {
                              final isSelected = state.filter.bookId == book.id;
                              return Padding(
                                padding: const EdgeInsets.only(
                                  left: AppSpacing.sm,
                                ),
                                child: ChoiceChip(
                                  selected: isSelected,
                                  showCheckmark: false,
                                  label: Text(book.title),
                                  onSelected: (_) => controller.setBookFilter(
                                    isSelected ? null : book.id,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      if (activeBookLektions.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: activeBookLektions.map((lektion) {
                              final isSelected =
                                  state.filter.lektionId == lektion.id;
                              return Padding(
                                padding: const EdgeInsets.only(
                                  right: AppSpacing.sm,
                                ),
                                child: ChoiceChip(
                                  selected: isSelected,
                                  showCheckmark: false,
                                  label: Text('L${lektion.number}'),
                                  onSelected: (_) =>
                                      controller.setLektionFilter(
                                        isSelected ? null : lektion.id,
                                      ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),

                      // Card list
                      if (state.cards.isEmpty)
                        EmptyStateView(
                          icon: Icons.style_rounded,
                          title: state.totalCards == 0
                              ? 'Your Leitner deck is empty'
                              : 'No cards match this filter',
                          subtitle: state.totalCards == 0
                              ? 'Import vocabulary from any Menschen Lektion in the Book tab or add a custom card.'
                              : 'Try clearing the active Box or Book filter.',
                          actionLabel: state.totalCards == 0
                              ? 'Add Custom Card'
                              : 'Clear Filters',
                          onAction: state.totalCards == 0
                              ? () => _showCardEditorSheet(context, ref)
                              : controller.clearFilters,
                        )
                      else
                        ...state.cards.map(
                          (card) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: _LeitnerCardRow(
                              card: card,
                              onEdit: () => _showCardEditorSheet(
                                context,
                                ref,
                                existing: card,
                              ),
                              onDelete: () async {
                                if (card.id != null) {
                                  await controller.deleteCard(card.id!);
                                }
                              },
                            ),
                          ),
                        ),
                    ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: PinnedGlassHeader(
                isScrolled: _isScrolled,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.glassSurface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: dictionaryState.isActive
                          ? AppColors.primaryAccent.withValues(alpha: 0.5)
                          : AppColors.glassBorder,
                    ),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: dictionaryController.onQueryChanged,
                    textInputAction: TextInputAction.search,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search German or Persian...',
                      hintStyle: textTheme.bodyMedium?.copyWith(
                        color: AppColors.textMuted,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.md,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: AppColors.primaryAccent,
                      ),
                      suffixIcon: dictionaryState.isActive
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 19,
                                color: AppColors.textSecondary,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                dictionaryController.clearQuery();
                                FocusScope.of(context).unfocus();
                              },
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showCardEditorSheet(
    BuildContext context,
    WidgetRef ref, {
    LeitnerCard? existing,
  }) async {
    final wordController = TextEditingController(text: existing?.word ?? '');
    final pluralController = TextEditingController(
      text: existing?.plural ?? '',
    );
    final verbController = TextEditingController(
      text: existing?.verbForms ?? '',
    );
    final meaningController = TextEditingController(
      text: existing?.persianMeaning ?? '',
    );
    final exampleDeController = TextEditingController(
      text: existing?.exampleDe ?? '',
    );
    final exampleFaController = TextEditingController(
      text: existing?.exampleFa ?? '',
    );
    String? selectedArticle = existing?.article;

    final saved = await showGlassBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setState) => SingleChildScrollView(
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
              Text(
                existing == null ? 'Add Leitner Card' : 'Edit Leitner Card',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                children: <String?>[null, 'der', 'die', 'das'].map((art) {
                  final isSelected = selectedArticle == art;
                  return ChoiceChip(
                    selected: isSelected,
                    showCheckmark: false,
                    label: Text(art ?? 'None'),
                    onSelected: (_) => setState(() => selectedArticle = art),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: wordController,
                decoration: const InputDecoration(
                  labelText: 'German Word *',
                  hintText: 'e.g. Bahnhof',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: meaningController,
                textDirection: TextDirection.rtl,
                decoration: const InputDecoration(
                  labelText: 'Persian Meaning *',
                  hintText: 'ایستگاه قطار',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: pluralController,
                decoration: const InputDecoration(
                  labelText: 'Plural (optional)',
                  hintText: 'die Bahnhöfe',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: verbController,
                decoration: const InputDecoration(
                  labelText: 'Verb Forms (optional)',
                  hintText: 'fährt · fuhr · ist gefahren',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: exampleDeController,
                decoration: const InputDecoration(
                  labelText: 'German Example (optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: exampleFaController,
                textDirection: TextDirection.rtl,
                decoration: const InputDecoration(
                  labelText: 'Persian Example (optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(true),
                child: Text(existing == null ? 'Add to Box 1' : 'Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved ?? false) {
      final controller = ref.read(vocabControllerProvider.notifier);
      if (existing == null) {
        final result = await controller.addCustomCard(
          word: wordController.text,
          persianMeaning: meaningController.text,
          article: selectedArticle,
          plural: pluralController.text,
          verbForms: verbController.text,
          exampleDe: exampleDeController.text,
          exampleFa: exampleFaController.text,
        );
        if (context.mounted && !result.isSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(result.failureOrNull?.message ?? 'Error')),
          );
        }
      } else {
        final updated = existing.copyWith(
          word: wordController.text.trim(),
          article: selectedArticle,
          clearArticle: selectedArticle == null,
          persianMeaning: meaningController.text.trim(),
          plural: pluralController.text.trim(),
          clearPlural: pluralController.text.trim().isEmpty,
          verbForms: verbController.text.trim(),
          clearVerbForms: verbController.text.trim().isEmpty,
          exampleDe: exampleDeController.text.trim(),
          clearExampleDe: exampleDeController.text.trim().isEmpty,
          exampleFa: exampleFaController.text.trim(),
          clearExampleFa: exampleFaController.text.trim().isEmpty,
        );
        await controller.updateCard(updated);
      }
    }

    wordController.dispose();
    pluralController.dispose();
    verbController.dispose();
    meaningController.dispose();
    exampleDeController.dispose();
    exampleFaController.dispose();
  }
}

class _LeitnerBoxTile extends StatelessWidget {
  const _LeitnerBoxTile({
    required this.summary,
    required this.isSelected,
    required this.onTap,
  });

  final LeitnerBoxSummary summary;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryAccent.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryAccent
                : (summary.dueCount > 0
                      ? AppColors.secondaryAccent.withValues(alpha: 0.35)
                      : AppColors.glassBorder),
          ),
        ),
        child: Column(
          children: <Widget>[
            Text(
              'B${summary.box}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected
                    ? AppColors.primaryAccent
                    : AppColors.textPrimary,
              ),
            ),
            Text(
              '${summary.intervalDays}d',
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${summary.totalCount}',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              '${summary.dueCount} due',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: summary.dueCount > 0
                    ? AppColors.warning
                    : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeitnerCardRow extends ConsumerWidget {
  const _LeitnerCardRow({
    required this.card,
    required this.onEdit,
    required this.onDelete,
  });

  final LeitnerCard card;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final article = GermanArticle.tryParse(card.article);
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
                  card.word,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: article?.color ?? AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Box ${card.box}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryAccent,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Listen',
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
                        .speak(card.displayGerman, speed: speed),
                  );
                },
              ),
              PopupMenuButton<String>(
                iconSize: 19,
                color: AppColors.surfaceElevated,
                onSelected: (action) {
                  if (action == 'edit') {
                    onEdit();
                  } else if (action == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (_) => const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
                  PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          PersianText(card.persianMeaning, fontSize: 15),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              if (card.lektionNumber != null)
                Text(
                  'L${card.lektionNumber} · ${card.bookTitle ?? ''}',
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              const Spacer(),
              Text(
                'Next: ${card.nextReviewDate}',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
