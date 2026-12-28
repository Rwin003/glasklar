import 'dart:async';
import 'dart:ui';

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
import '../../../../core/widgets/offline_status_banner.dart';
import '../../../../core/widgets/pinned_glass_header.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../domain/entities/book_entities.dart';
import '../../domain/entities/pdf_lektion_import.dart';
import '../controllers/book_controller.dart';
import '../controllers/import_pdf_lektion_controller.dart';

/// Clean 2-step frosted-glass screen for importing a single Lektion from a PDF via AI.
class ImportPdfLektionScreen extends ConsumerStatefulWidget {
  const ImportPdfLektionScreen({super.key});

  @override
  ConsumerState<ImportPdfLektionScreen> createState() =>
      _ImportPdfLektionScreenState();
}

class _ImportPdfLektionScreenState
    extends ConsumerState<ImportPdfLektionScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _newBookTitleController = TextEditingController();
  final TextEditingController _lektionNumberController =
      TextEditingController();
  final TextEditingController _startPageController = TextEditingController();
  final TextEditingController _endPageController = TextEditingController();
  final TextEditingController _topicHintController = TextEditingController();
  final TextEditingController _draftTitleController = TextEditingController();
  final TextEditingController _draftRoleplayController =
      TextEditingController();

  bool _isScrolled = false;
  bool _syncedDraftControllers = false;
  int _lastSyncedLektionNumber = -1;

  static const List<String> _cefrLevels = <String>[
    'A1.1',
    'A1.2',
    'A2.1',
    'A2.2',
    'B1.1',
    'B1.2',
    'B2',
  ];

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
    _newBookTitleController.dispose();
    _lektionNumberController.dispose();
    _startPageController.dispose();
    _endPageController.dispose();
    _topicHintController.dispose();
    _draftTitleController.dispose();
    _draftRoleplayController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final scrolled =
        _scrollController.hasClients && _scrollController.offset > 4;
    if (scrolled != _isScrolled) {
      setState(() => _isScrolled = scrolled);
    }
  }

  Future<void> _handleSave(ImportPdfLektionController controller) async {
    final conflict = await controller.checkExistingConflict();
    if (!mounted) {
      return;
    }

    var strategy = LektionConflictStrategy.merge;
    if (conflict != null) {
      final chosen = await showDialog<LektionConflictStrategy>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.55),
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.xl,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.glassSurface.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Lektion ${conflict.number} Already Exists',
                      style: Theme.of(dialogContext).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'This book already has "Lektion ${conflict.number}: ${conflict.title}". Merge adds only new words and ignores duplicates so existing progress stays intact.',
                      style: Theme.of(dialogContext).textTheme.bodyMedium
                          ?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton(
                      onPressed: () =>
                          Navigator.of(dialogContext)
                              .pop(LektionConflictStrategy.merge),
                      child: const Text('Merge (Ignore Duplicates)'),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text('Cancel'),
                          ),
                        ),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                Navigator.of(dialogContext)
                                    .pop(LektionConflictStrategy.overwrite),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.warning,
                              side: BorderSide(
                                color: AppColors.warning.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                            ),
                            child: const Text('Overwrite'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      if (chosen == null || !mounted) {
        return;
      }
      strategy = chosen;
    }

    final result = await controller.saveDraft(conflictStrategy: strategy);
    if (!mounted) {
      return;
    }

    result.when(
      success: (summary) {
        unawaited(HapticFeedback.mediumImpact());
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(summary.toSummaryMessage())));
        Navigator.of(context).pop();
      },
      failure: (failure) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(importPdfLektionControllerProvider);
    final controller = ref.read(importPdfLektionControllerProvider.notifier);
    final books =
        ref.watch(bookControllerProvider).value?.books ?? const <Book>[];
    final hasApiKey = ref.watch(hasApiKeyProvider).value ?? false;
    final headerClearance = PinnedGlassHeader.topClearance(context, 64);

    if (!state.isStepTwo &&
        _lastSyncedLektionNumber != state.lektionNumber &&
        _lektionNumberController.text != state.lektionNumber.toString()) {
      _lektionNumberController.text = state.lektionNumber.toString();
      _lastSyncedLektionNumber = state.lektionNumber;
    }

    if (state.isStepTwo && !_syncedDraftControllers) {
      _draftTitleController.text = state.draft!.title;
      _draftRoleplayController.text = state.draft!.roleplayScenario;
      _syncedDraftControllers = true;
    } else if (!state.isStepTwo && _syncedDraftControllers) {
      _syncedDraftControllers = false;
    }

    return Scaffold(
      body: AmbientBackground(
        child: Stack(
          children: <Widget>[
            ListView(
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                headerClearance + AppSpacing.md,
                AppSpacing.screenPadding,
                AppSpacing.xxl,
              ),
              children: <Widget>[
                if (!hasApiKey) ...<Widget>[
                  OfflineStatusBanner(
                    icon: Icons.key_off_rounded,
                    message: 'Add a Gemini API key in Settings to extract Lektions from PDF.',
                    actionLabel: 'Settings',
                    onAction: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (state.errorMessage != null) ...<Widget>[
                  _ErrorBanner(message: state.errorMessage!),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (!state.isStepTwo)
                  _StepOneConfigView(
                    state: state,
                    books: books,
                    hasApiKey: hasApiKey,
                    newBookTitleController: _newBookTitleController,
                    lektionNumberController: _lektionNumberController,
                    startPageController: _startPageController,
                    endPageController: _endPageController,
                    topicHintController: _topicHintController,
                    onPickPdf: controller.pickPdfFile,
                    onToggleCreateNewBook: controller.setCreateNewBook,
                    onSelectBook: controller.selectExistingBook,
                    onNewBookTitleChanged: controller.setNewBookTitle,
                    onNewBookLevelChanged: controller.setNewBookCefrLevel,
                    onLektionNumberChanged: (raw) {
                      final parsed = int.tryParse(raw.trim());
                      if (parsed != null) {
                        _lastSyncedLektionNumber = parsed;
                        controller.setLektionNumber(parsed);
                      } else {
                        controller.setLektionNumber(0);
                      }
                    },
                    onStartPageChanged: (raw) {
                      final trimmed = raw.trim();
                      controller.setStartPage(
                        trimmed.isEmpty ? null : int.tryParse(trimmed),
                      );
                    },
                    onEndPageChanged: (raw) {
                      final trimmed = raw.trim();
                      controller.setEndPage(
                        trimmed.isEmpty ? null : int.tryParse(trimmed),
                      );
                    },
                    onTopicHintChanged: controller.setTopicHint,
                    onExtract: controller.extractLektion,
                    cefrLevels: _cefrLevels,
                  )
                else
                  _StepTwoPreviewView(
                    state: state,
                    titleController: _draftTitleController,
                    roleplayController: _draftRoleplayController,
                    onTitleChanged: controller.updateDraftTitle,
                    onRoleplayChanged: controller.updateDraftRoleplay,
                    onRemoveGrammar: controller.removeGrammarTopic,
                    onToggleVocab: controller.toggleVocabSelected,
                    onSetAllVocab: controller.setAllVocabSelected,
                    onToggleLeitner: controller.setAddToLeitner,
                    onBackToSetup: controller.backToSetup,
                    onSave: () => _handleSave(controller),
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
                    IconButton(
                      tooltip: 'Back',
                      onPressed: state.isBusy
                          ? null
                          : () {
                              if (state.isStepTwo) {
                                controller.backToSetup();
                              } else {
                                Navigator.of(context).pop();
                              }
                            },
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 20,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'Import Lektion (PDF)',
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.primaryAccent.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        state.isStepTwo ? 'Step 2/2' : 'Step 1/2',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepOneConfigView extends StatelessWidget {
  const _StepOneConfigView({
    required this.state,
    required this.books,
    required this.hasApiKey,
    required this.newBookTitleController,
    required this.lektionNumberController,
    required this.startPageController,
    required this.endPageController,
    required this.topicHintController,
    required this.onPickPdf,
    required this.onToggleCreateNewBook,
    required this.onSelectBook,
    required this.onNewBookTitleChanged,
    required this.onNewBookLevelChanged,
    required this.onLektionNumberChanged,
    required this.onStartPageChanged,
    required this.onEndPageChanged,
    required this.onTopicHintChanged,
    required this.onExtract,
    required this.cefrLevels,
  });

  final ImportPdfLektionState state;
  final List<Book> books;
  final bool hasApiKey;
  final TextEditingController newBookTitleController;
  final TextEditingController lektionNumberController;
  final TextEditingController startPageController;
  final TextEditingController endPageController;
  final TextEditingController topicHintController;
  final VoidCallback onPickPdf;
  final ValueChanged<bool> onToggleCreateNewBook;
  final ValueChanged<int> onSelectBook;
  final ValueChanged<String> onNewBookTitleChanged;
  final ValueChanged<String> onNewBookLevelChanged;
  final ValueChanged<String> onLektionNumberChanged;
  final ValueChanged<String> onStartPageChanged;
  final ValueChanged<String> onEndPageChanged;
  final ValueChanged<String> onTopicHintChanged;
  final VoidCallback onExtract;
  final List<String> cefrLevels;

  String _formatSizeMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb < 0.1) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${mb.toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final buttonLabel = switch (state.stage) {
      PdfExtractionStage.uploading => 'Uploading PDF...',
      PdfExtractionStage.analyzing => 'Analyzing Lektion...',
      _ => 'Extract Lektion with AI',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // PDF File Picker Card
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: AppColors.primaryAccent,
                    size: 24,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Source Textbook PDF',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Pick either a single-Lektion PDF or a full book PDF (up to 50 MB).',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (state.hasPdf) ...<Widget>[
                TranslucentListCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  borderColor: state.isOversizedPdf
                      ? AppColors.error.withValues(alpha: 0.45)
                      : AppColors.primaryAccent.withValues(alpha: 0.35),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.description_outlined,
                        color: AppColors.secondaryAccent,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              state.selectedFileName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${_formatSizeMb(state.selectedFileSizeBytes!)} · '
                              '${state.isOversizedPdf ? 'Exceeds 50 MB limit' : (state.usesFilesApi ? 'Gemini Files API (auto-deleted)' : 'Direct inline upload')}',
                              style: textTheme.bodySmall?.copyWith(
                                color: state.isOversizedPdf
                                    ? AppColors.error
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: state.isBusy ? null : onPickPdf,
                  icon: const Icon(Icons.attach_file_rounded),
                  label: Text(
                    state.hasPdf ? 'Change PDF File' : 'Pick PDF File',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Target Book Selector Card
        TranslucentListCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Target Book',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Create New Book'),
                value: state.createNewBook,
                onChanged: state.isBusy ? null : onToggleCreateNewBook,
              ),
              const SizedBox(height: AppSpacing.xs),
              if (state.createNewBook) ...<Widget>[
                TextField(
                  controller: newBookTitleController,
                  enabled: !state.isBusy,
                  onChanged: onNewBookTitleChanged,
                  decoration: const InputDecoration(
                    labelText: 'New Book Title',
                    hintText: 'e.g. Menschen B1.1',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  key: ValueKey<String>(state.newBookCefrLevel),
                  initialValue: cefrLevels.contains(state.newBookCefrLevel)
                      ? state.newBookCefrLevel
                      : 'B1.1',
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: const InputDecoration(labelText: 'CEFR Level'),
                  items: cefrLevels
                      .map(
                        (lvl) => DropdownMenuItem<String>(
                          value: lvl,
                          child: Text(lvl),
                        ),
                      )
                      .toList(),
                  onChanged: state.isBusy
                      ? null
                      : (lvl) {
                          if (lvl != null) {
                            onNewBookLevelChanged(lvl);
                          }
                        },
                ),
              ] else if (books.isNotEmpty)
                DropdownButtonFormField<int>(
                  key: ValueKey<int?>(state.selectedBookId),
                  initialValue: books.any((b) => b.id == state.selectedBookId)
                      ? state.selectedBookId
                      : books.first.id,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: const InputDecoration(labelText: 'Existing Book'),
                  items: books
                      .map(
                        (book) => DropdownMenuItem<int>(
                          value: book.id,
                          child: Text(
                            '${book.title} (${book.cefrLevel})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: state.isBusy
                      ? null
                      : (id) {
                          if (id != null) {
                            onSelectBook(id);
                          }
                        },
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Lektion Target & Optional Page Range
        TranslucentListCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Lektion Target',
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: lektionNumberController,
                enabled: !state.isBusy,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                onChanged: onLektionNumberChanged,
                decoration: const InputDecoration(
                  labelText: 'Lektion Number',
                  hintText: 'e.g. 13',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: startPageController,
                      enabled: !state.isBusy,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: onStartPageChanged,
                      decoration: const InputDecoration(
                        labelText: 'Start Page (opt.)',
                        hintText: 'e.g. 12',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: endPageController,
                      enabled: !state.isBusy,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: onEndPageChanged,
                      decoration: const InputDecoration(
                        labelText: 'End Page (opt.)',
                        hintText: 'e.g. 19',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Leave empty if the PDF contains only this single Lektion.',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: topicHintController,
                enabled: !state.isBusy,
                onChanged: onTopicHintChanged,
                decoration: const InputDecoration(
                  labelText: 'Topic / Title Hint (optional)',
                  hintText: 'e.g. Rund ums Wohnen',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: (!hasApiKey || state.isBusy || state.isOversizedPdf)
                ? null
                : onExtract,
            icon: state.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.textPrimary,
                    ),
                  )
                : const Icon(Icons.auto_awesome_rounded),
            label: Text(buttonLabel),
          ),
        ),
      ],
    );
  }
}

class _StepTwoPreviewView extends StatelessWidget {
  const _StepTwoPreviewView({
    required this.state,
    required this.titleController,
    required this.roleplayController,
    required this.onTitleChanged,
    required this.onRoleplayChanged,
    required this.onRemoveGrammar,
    required this.onToggleVocab,
    required this.onSetAllVocab,
    required this.onToggleLeitner,
    required this.onBackToSetup,
    required this.onSave,
  });

  final ImportPdfLektionState state;
  final TextEditingController titleController;
  final TextEditingController roleplayController;
  final ValueChanged<String> onTitleChanged;
  final ValueChanged<String> onRoleplayChanged;
  final ValueChanged<int> onRemoveGrammar;
  final ValueChanged<int> onToggleVocab;
  final ValueChanged<bool> onSetAllVocab;
  final ValueChanged<bool> onToggleLeitner;
  final VoidCallback onBackToSetup;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final draft = state.draft!;
    final textTheme = Theme.of(context).textTheme;
    final allSelected =
        draft.vocabulary.isNotEmpty &&
        draft.selectedVocabCount == draft.vocabulary.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Editable Lektion Metadata
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Review Lektion ${draft.number}',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: titleController,
                enabled: !state.isBusy,
                onChanged: onTitleChanged,
                decoration: const InputDecoration(
                  labelText: 'Lektion Title (German)',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: roleplayController,
                enabled: !state.isBusy,
                maxLines: 3,
                onChanged: onRoleplayChanged,
                decoration: const InputDecoration(
                  labelText: 'Roleplay Scenario',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Grammar Topics (Removable)
        Text(
          'GRAMMAR TOPICS (${draft.grammarTopics.length})',
          style: textTheme.labelSmall?.copyWith(
            color: AppColors.textSecondary,
            letterSpacing: 1.0,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (draft.grammarTopics.isEmpty)
          const TranslucentListCard(
            child: Text(
              'No grammar topics extracted.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          ...draft.grammarTopics.asMap().entries.map((entry) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: TranslucentListCard(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: GermanText(
                        entry.value,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove topic',
                      visualDensity: VisualDensity.compact,
                      onPressed: state.isBusy
                          ? null
                          : () => onRemoveGrammar(entry.key),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: AppSpacing.lg),

        // Extracted Vocabulary Checkable List (60fps TranslucentListCard — no BackdropFilter)
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'VOCABULARY · ${draft.vocabulary.length} extracted (${draft.selectedVocabCount} selected)',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (draft.vocabulary.isNotEmpty)
              TextButton(
                onPressed: state.isBusy
                    ? null
                    : () => onSetAllVocab(!allSelected),
                child: Text(allSelected ? 'Deselect All' : 'Select All'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (draft.vocabulary.isEmpty)
          const TranslucentListCard(
            child: Text(
              'No vocabulary items extracted.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          ...draft.vocabulary.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            final article = GermanArticle.tryParse(item.article);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: TranslucentListCard(
                onTap: state.isBusy ? null : () => onToggleVocab(idx),
                borderColor: item.isSelected
                    ? AppColors.primaryAccent.withValues(alpha: 0.35)
                    : AppColors.glassBorder,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Checkbox(
                      value: item.isSelected,
                      onChanged: state.isBusy
                          ? null
                          : (_) => onToggleVocab(idx),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              if (article != null)
                                ArticleBadge(article: article, compact: true),
                              GermanText(
                                item.word,
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color:
                                      article?.color ?? AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          if (item.plural != null && item.plural!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: GermanText(
                                'Pl.: ${item.plural}',
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          if (item.verbForms != null &&
                              item.verbForms!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: GermanText(
                                item.verbForms!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          PersianText(
                            item.persianMeaning,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                          if (item.exampleDe != null &&
                              item.exampleDe!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: GermanText(
                                item.exampleDe!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          if (item.exampleFa != null &&
                              item.exampleFa!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: PersianText(
                                item.exampleFa!,
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: AppSpacing.md),

        // Optional Leitner Box 1 toggle (default false)
        TranslucentListCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Also add selected words to Leitner Box 1'),
            subtitle: const Text(
              'Duplicate-safe. All selected words are always indexed in the offline dictionary.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            value: state.addToLeitner,
            onChanged: state.isBusy ? null : onToggleLeitner,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        Row(
          children: <Widget>[
            OutlinedButton(
              onPressed: state.isBusy ? null : onBackToSetup,
              child: const Text('Back'),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: state.isBusy ? null : onSave,
                  icon: state.stage == PdfExtractionStage.saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.textPrimary,
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    state.stage == PdfExtractionStage.saving
                        ? 'Saving...'
                        : 'Save Lektion',
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return TranslucentListCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      backgroundColor: AppColors.error.withValues(alpha: 0.1),
      borderColor: AppColors.error.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.textPrimary, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
