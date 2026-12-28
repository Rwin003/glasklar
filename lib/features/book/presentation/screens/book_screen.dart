import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/empty_state_view.dart';
import '../../../../core/widgets/glass_bottom_sheet.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/glass_confirm_dialog.dart';
import '../../../../core/widgets/pinned_glass_header.dart';
import '../../domain/entities/book_entities.dart';
import '../controllers/book_controller.dart';
import 'import_pdf_lektion_screen.dart';
import 'lektion_detail_screen.dart';

/// Tab 2 — Extensible Multi-Book Curriculum browser (`Menschen A2.1`, `A2.2`, etc.).
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({super.key});

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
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
    final bookAsync = ref.watch(bookControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final headerClearance = PinnedGlassHeader.topClearance(context, 74);

    return bookAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) =>
          Center(child: Text('Failed to load curriculum: $error')),
      data: (state) {
        final activeBook = state.activeBook;
        return Stack(
          children: <Widget>[
            ListView(
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                headerClearance + AppSpacing.md,
                AppSpacing.screenPadding,
                AppSpacing.floatingNavClearance,
              ),
              children: <Widget>[
                if (activeBook != null) ...<Widget>[
                  _BookProgressHeader(
                    book: activeBook,
                    onEdit: () => _showEditBookDialog(context, ref, activeBook),
                    onDelete: () =>
                        _confirmAndDeleteBook(context, ref, activeBook),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                if (state.books.isEmpty)
                  EmptyStateView(
                    icon: Icons.library_books_outlined,
                    title: 'No books installed',
                    subtitle: 'Create a custom textbook, import a JSON pack, or extract a Lektion from PDF.',
                    actionLabel: 'Add Book',
                    onAction: () => _showAddOptionsSheet(context, ref, null),
                  )
                else if (state.lektions.isEmpty)
                  EmptyStateView(
                    icon: Icons.menu_book_rounded,
                    title: 'No Lektions yet',
                    subtitle: 'Add your first custom Lektion or import a structured JSON book pack.',
                    actionLabel: 'Add Lektion',
                    onAction: activeBook == null
                        ? null
                        : () => _showAddLektionDialog(context, ref, activeBook),
                  )
                else
                  ...state.lektions.map((lektion) {
                    final isCurrent =
                        lektion.number == state.currentLektionNumber;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _LektionRowCard(
                        lektion: lektion,
                        isCurrent: isCurrent,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LektionDetailScreen(
                                lektion: lektion,
                                isCurrentLektion: isCurrent,
                              ),
                            ),
                          );
                        },
                        onToggleComplete: () {
                          unawaited(HapticFeedback.selectionClick());
                          unawaited(
                            ref
                                .read(bookControllerProvider.notifier)
                                .toggleLektionCompleted(lektion),
                          );
                        },
                        onDelete: () =>
                            _confirmAndDeleteLektion(context, ref, lektion),
                      ),
                    );
                  }),
                if (activeBook != null && state.lektions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      'Tip: Tap + above to import future books (B1.1, B1.2) as JSON packs.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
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
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _BookSwitcherPill(
                        books: state.books,
                        activeBook: activeBook,
                        onSelect: (bookId) {
                          unawaited(HapticFeedback.selectionClick());
                          unawaited(
                            ref
                                .read(bookControllerProvider.notifier)
                                .selectBook(bookId),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _AddBookIconButton(
                      onPressed: () =>
                          _showAddOptionsSheet(context, ref, activeBook),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showAddOptionsSheet(
    BuildContext context,
    WidgetRef ref,
    Book? activeBook,
  ) async {
    final hasApiKey = ref.read(hasApiKeyProvider).value ?? false;
    await showGlassBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          AppSpacing.sm,
          AppSpacing.screenPadding,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Extend Curriculum',
              style: Theme.of(sheetContext).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.md),
            TranslucentListCard(
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ImportPdfLektionScreen(),
                  ),
                );
              },
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.picture_as_pdf_outlined,
                  color: AppColors.primaryAccent,
                ),
                title: const Text('Import Lektion from PDF (AI)'),
                subtitle: Text(
                  hasApiKey
                      ? 'Extract one Lektion from a textbook PDF with preview & filtering.'
                      : 'Requires a Gemini API key in Settings and internet access.',
                  style: TextStyle(
                    color: hasApiKey
                        ? AppColors.textSecondary
                        : AppColors.warning,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TranslucentListCard(
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final result = await ref
                    .read(bookControllerProvider.notifier)
                    .pickAndImportBookPack();
                if (!context.mounted) {
                  return;
                }
                result.when(
                  success: (pack) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Imported "${pack.title}" (${pack.lektions.length} Lektions).',
                        ),
                      ),
                    );
                  },
                  failure: (failure) {
                    if (failure.message != 'Import cancelled.') {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(failure.message)));
                    }
                  },
                );
              },
              child: const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.file_upload_outlined,
                  color: AppColors.primaryAccent,
                ),
                title: Text('Import Book Pack (.json)'),
                subtitle: Text(
                  'Load a validated JSON pack (e.g., B1.1) without rebuilding.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TranslucentListCard(
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_showCreateBookDialog(context, ref));
              },
              child: const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.library_books_outlined,
                  color: AppColors.secondaryAccent,
                ),
                title: Text('Create Custom Book'),
                subtitle: Text(
                  'Start a new textbook container with your own CEFR level.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ),
            if (activeBook != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              TranslucentListCard(
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_showAddLektionDialog(context, ref, activeBook));
                },
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppColors.success,
                  ),
                  title: Text('Add Lektion to ${activeBook.title}'),
                  subtitle: const Text(
                    'Add a custom chapter, grammar notes, and roleplay prompt.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showCreateBookDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final titleController = TextEditingController();
    var selectedLevel = 'B1.1';
    const levels = <String>[
      'A1.1',
      'A1.2',
      'A2.1',
      'A2.2',
      'B1.1',
      'B1.2',
      'B2',
    ];

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: const Text('Create Custom Book'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Book Title',
                  hintText: 'e.g. Menschen B1.1',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: selectedLevel,
                dropdownColor: AppColors.surfaceElevated,
                decoration: const InputDecoration(labelText: 'CEFR Level'),
                items: levels
                    .map(
                      (level) => DropdownMenuItem<String>(
                        value: level,
                        child: Text(level),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => selectedLevel = value);
                  }
                },
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    if (created ?? false) {
      final trimmedTitle = titleController.text.trim();
      final result = await ref
          .read(bookControllerProvider.notifier)
          .createCustomBook(title: trimmedTitle, cefrLevel: selectedLevel);
      if (context.mounted) {
        result.when(
          success: (_) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Created "$trimmedTitle" ($selectedLevel).'),
              ),
            );
          },
          failure: (failure) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(failure.message)));
          },
        );
      }
    }
    titleController.dispose();
  }

  Future<void> _showAddLektionDialog(
    BuildContext context,
    WidgetRef ref,
    Book activeBook,
  ) async {
    final numberController = TextEditingController(
      text: (activeBook.totalCount + 1).toString(),
    );
    final titleController = TextEditingController();
    final grammarController = TextEditingController();
    final roleplayController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: Text('Add Lektion (${activeBook.title})'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: numberController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lektion Number'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'e.g. Arbeit & Freizeit',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: grammarController,
                decoration: const InputDecoration(
                  labelText: 'Grammar Topics (comma-separated)',
                  hintText: 'e.g. Passiv Präsens, Nebensätze mit obwohl',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: roleplayController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Roleplay Scenario (optional)',
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (saved ?? false) {
      final number = int.tryParse(numberController.text.trim()) ?? 0;
      final topics = grammarController.text
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();
      final result = await ref
          .read(bookControllerProvider.notifier)
          .addCustomLektion(
            bookId: activeBook.id,
            number: number,
            title: titleController.text,
            grammarTopics: topics,
            roleplayScenario: roleplayController.text,
          );
      if (context.mounted && !result.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.failureOrNull?.message ?? 'Error')),
        );
      }
    }

    numberController.dispose();
    titleController.dispose();
    grammarController.dispose();
    roleplayController.dispose();
  }

  Future<void> _showEditBookDialog(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final titleController = TextEditingController(text: book.title);
    const levels = <String>[
      'A1.1',
      'A1.2',
      'A2.1',
      'A2.2',
      'B1.1',
      'B1.2',
      'B2',
    ];
    var selectedLevel = levels.contains(book.cefrLevel)
        ? book.cefrLevel
        : 'A2.1';

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: const Text('Edit Book'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Book Title'),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: selectedLevel,
                dropdownColor: AppColors.surfaceElevated,
                decoration: const InputDecoration(labelText: 'CEFR Level'),
                items: levels
                    .map(
                      (level) => DropdownMenuItem<String>(
                        value: level,
                        child: Text(level),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => selectedLevel = value);
                  }
                },
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved ?? false) {
      final result = await ref
          .read(bookControllerProvider.notifier)
          .updateBook(
            bookId: book.id,
            title: titleController.text,
            cefrLevel: selectedLevel,
          );
      if (context.mounted) {
        result.when(
          success: (_) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Updated "${titleController.text.trim()}" ($selectedLevel).',
                ),
              ),
            );
          },
          failure: (failure) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(failure.message)));
          },
        );
      }
    }
    titleController.dispose();
  }

  Future<void> _confirmAndDeleteBook(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: 'Delete Book?',
      message:
          'Are you sure you want to delete "${book.title}"? All ${book.totalCount} Lektion${book.totalCount == 1 ? '' : 's'} and their vocabulary list entries will be removed. Your Leitner flashcards will stay safe.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !context.mounted) {
      return;
    }

    final result = await ref
        .read(bookControllerProvider.notifier)
        .deleteBook(book.id);
    if (!context.mounted) {
      return;
    }
    result.when(
      success: (_) {
        unawaited(HapticFeedback.mediumImpact());
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Deleted "${book.title}".')));
      },
      failure: (failure) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      },
    );
  }

  Future<void> _confirmAndDeleteLektion(
    BuildContext context,
    WidgetRef ref,
    Lektion lektion,
  ) async {
    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: 'Delete Lektion ${lektion.number}?',
      message:
          'Are you sure you want to delete "Lektion ${lektion.number}: ${lektion.title}" and its ${lektion.vocabCount} vocab entr${lektion.vocabCount == 1 ? 'y' : 'ies'}? Your Leitner flashcards will stay safe.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !context.mounted) {
      return;
    }

    final result = await ref
        .read(bookControllerProvider.notifier)
        .deleteLektion(lektion.id);
    if (!context.mounted) {
      return;
    }
    result.when(
      success: (_) {
        unawaited(HapticFeedback.mediumImpact());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Deleted Lektion ${lektion.number}.')),
        );
      },
      failure: (failure) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      },
    );
  }
}

class _BookSwitcherPill extends StatelessWidget {
  const _BookSwitcherPill({
    required this.books,
    required this.activeBook,
    required this.onSelect,
  });

  final List<Book> books;
  final Book? activeBook;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return TranslucentListCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      borderRadius: 18,
      backgroundColor: AppColors.glassSurface.withValues(alpha: 0.72),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: activeBook?.id,
          isExpanded: true,
          dropdownColor: AppColors.surfaceElevated,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.primaryAccent,
          ),
          hint: const Text(
            'No books installed',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          items: books
              .map(
                (book) => DropdownMenuItem<int>(
                  value: book.id,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          book.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryAccent.withValues(
                            alpha: 0.16,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          book.cefrLevel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (bookId) {
            if (bookId != null && bookId != activeBook?.id) {
              onSelect(bookId);
            }
          },
        ),
      ),
    );
  }
}

class _AddBookIconButton extends StatelessWidget {
  const _AddBookIconButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TranslucentListCard(
      padding: EdgeInsets.zero,
      borderRadius: 18,
      backgroundColor: AppColors.glassSurface.withValues(alpha: 0.72),
      onTap: onPressed,
      child: const SizedBox(
        width: 52,
        height: 54,
        child: Icon(Icons.add_rounded, color: AppColors.primaryAccent),
      ),
    );
  }
}

class _BookProgressHeader extends StatelessWidget {
  const _BookProgressHeader({
    required this.book,
    required this.onEdit,
    required this.onDelete,
  });

  final Book book;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return TranslucentListCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${book.title} · ${book.cefrLevel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${book.completedCount}/${book.totalCount} Lektions',
                      style: textTheme.labelMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit book',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: AppColors.textSecondary,
                ),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: 'Delete book',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: AppColors.error,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: book.progress,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.primaryAccent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LektionRowCard extends StatelessWidget {
  const _LektionRowCard({
    required this.lektion,
    required this.isCurrent,
    required this.onTap,
    required this.onToggleComplete,
    required this.onDelete,
  });

  final Lektion lektion;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onToggleComplete;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return TranslucentListCard(
      onTap: onTap,
      borderColor: isCurrent
          ? AppColors.primaryAccent.withValues(alpha: 0.55)
          : AppColors.glassBorder,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          GestureDetector(
            onTap: onToggleComplete,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: Icon(
                lektion.isCompleted
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: lektion.isCompleted
                    ? AppColors.success
                    : AppColors.textMuted,
                size: 24,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'Lektion ${lektion.number}',
                      style: textTheme.labelSmall?.copyWith(
                        color: isCurrent
                            ? AppColors.primaryAccent
                            : AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (isCurrent) ...<Widget>[
                      const SizedBox(width: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryAccent.withValues(
                            alpha: 0.18,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'CURRENT',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryAccent,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                GermanText(
                  lektion.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${lektion.grammarTopics.length} grammar · ${lektion.vocabCount} vocab',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Lektion options',
            color: AppColors.surfaceElevated,
            padding: EdgeInsets.zero,
            icon: const Icon(
              Icons.more_vert_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onSelected: (value) {
              if (value == 'toggle') {
                onToggleComplete();
              } else if (value == 'delete') {
                onDelete();
              }
            },
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'toggle',
                child: Row(
                  children: <Widget>[
                    Icon(
                      lektion.isCompleted
                          ? Icons.radio_button_unchecked_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: AppColors.textPrimary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      lektion.isCompleted
                          ? 'Mark In Progress'
                          : 'Mark Complete',
                    ),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'delete',
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.error,
                    ),
                    SizedBox(width: AppSpacing.sm),
                    Text(
                      'Delete Lektion',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
