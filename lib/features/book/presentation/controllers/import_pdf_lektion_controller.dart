import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/network/gemini_client.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../../vocab/presentation/controllers/vocab_controller.dart';
import '../../data/pdf_lektion_import_service.dart';
import '../../domain/entities/book_entities.dart';
import '../../domain/entities/pdf_lektion_import.dart';
import 'book_controller.dart';

/// Provides the size-aware Gemini PDF Lektion extraction service.
final pdfLektionImportServiceProvider = Provider<PdfLektionImportService>((
  ref,
) {
  return PdfLektionImportService(
    geminiClient: ref.watch(geminiClientProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
    preferences: ref.watch(preferencesServiceProvider),
  );
});

/// Immutable UI state driving the 2-step AI PDF Lektion Importer screen.
class ImportPdfLektionState {
  const ImportPdfLektionState({
    this.selectedFileName,
    this.selectedFileSizeBytes,
    this.selectedFilePath,
    this.selectedFileBytes,
    this.createNewBook = false,
    this.selectedBookId,
    this.newBookTitle = '',
    this.newBookCefrLevel = 'B1.1',
    this.lektionNumber = 1,
    this.startPage,
    this.endPage,
    this.topicHint = '',
    this.stage = PdfExtractionStage.idle,
    this.errorMessage,
    this.draft,
    this.addToLeitner = false,
  });

  final String? selectedFileName;
  final int? selectedFileSizeBytes;
  final String? selectedFilePath;
  final Uint8List? selectedFileBytes;

  final bool createNewBook;
  final int? selectedBookId;
  final String newBookTitle;
  final String newBookCefrLevel;
  final int lektionNumber;
  final int? startPage;
  final int? endPage;
  final String topicHint;

  final PdfExtractionStage stage;
  final String? errorMessage;

  final ExtractedLektionDraft? draft;
  final bool addToLeitner;

  bool get hasPdf =>
      selectedFileName != null &&
      selectedFileSizeBytes != null &&
      (selectedFilePath != null || selectedFileBytes != null);

  bool get isOversizedPdf =>
      selectedFileSizeBytes != null &&
      selectedFileSizeBytes! > GeminiClient.maxUploadPdfBytes;

  bool get usesFilesApi =>
      selectedFileSizeBytes != null &&
      selectedFileSizeBytes! > GeminiClient.maxInlinePdfBytes &&
      selectedFileSizeBytes! <= GeminiClient.maxUploadPdfBytes;

  bool get isBusy =>
      stage == PdfExtractionStage.uploading ||
      stage == PdfExtractionStage.analyzing ||
      stage == PdfExtractionStage.saving;

  bool get isStepTwo => draft != null;

  ImportPdfLektionState copyWith({
    String? selectedFileName,
    int? selectedFileSizeBytes,
    String? selectedFilePath,
    Uint8List? selectedFileBytes,
    bool clearFile = false,
    bool? createNewBook,
    int? selectedBookId,
    String? newBookTitle,
    String? newBookCefrLevel,
    int? lektionNumber,
    int? startPage,
    bool clearStartPage = false,
    int? endPage,
    bool clearEndPage = false,
    String? topicHint,
    PdfExtractionStage? stage,
    String? errorMessage,
    bool clearError = false,
    ExtractedLektionDraft? draft,
    bool clearDraft = false,
    bool? addToLeitner,
  }) {
    return ImportPdfLektionState(
      selectedFileName: clearFile
          ? null
          : (selectedFileName ?? this.selectedFileName),
      selectedFileSizeBytes: clearFile
          ? null
          : (selectedFileSizeBytes ?? this.selectedFileSizeBytes),
      selectedFilePath: clearFile
          ? null
          : (selectedFilePath ?? this.selectedFilePath),
      selectedFileBytes: clearFile
          ? null
          : (selectedFileBytes ?? this.selectedFileBytes),
      createNewBook: createNewBook ?? this.createNewBook,
      selectedBookId: selectedBookId ?? this.selectedBookId,
      newBookTitle: newBookTitle ?? this.newBookTitle,
      newBookCefrLevel: newBookCefrLevel ?? this.newBookCefrLevel,
      lektionNumber: lektionNumber ?? this.lektionNumber,
      startPage: clearStartPage ? null : (startPage ?? this.startPage),
      endPage: clearEndPage ? null : (endPage ?? this.endPage),
      topicHint: topicHint ?? this.topicHint,
      stage: stage ?? this.stage,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      draft: clearDraft ? null : (draft ?? this.draft),
      addToLeitner: addToLeitner ?? this.addToLeitner,
    );
  }
}

/// Manages PDF selection, Gemini extraction progress, preview filtering, and save.
class ImportPdfLektionController extends Notifier<ImportPdfLektionState> {
  @override
  ImportPdfLektionState build() {
    final bookState = ref.watch(bookControllerProvider).value;
    final activeBook = bookState?.activeBook;
    final nextNumber = _computeNextLektionNumber(
      bookState?.lektions ?? const <Lektion>[],
    );
    return ImportPdfLektionState(
      selectedBookId: activeBook?.id,
      lektionNumber: nextNumber,
    );
  }

  int _computeNextLektionNumber(List<Lektion> lektions) {
    if (lektions.isEmpty) {
      return 1;
    }
    var maxNum = 0;
    for (final lektion in lektions) {
      if (lektion.number > maxNum) {
        maxNum = lektion.number;
      }
    }
    return maxNum + 1;
  }

  /// Opens the native file picker restricted strictly to `.pdf` files.
  Future<void> pickPdfFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const <String>['pdf'],
      );
      if (file == null) {
        return;
      }

      final filePath = file.path;
      Uint8List? cachedBytes;
      int sizeBytes;
      if (filePath != null && filePath.isNotEmpty) {
        sizeBytes = await File(filePath).length();
      } else {
        cachedBytes = await file.readAsBytes();
        sizeBytes = cachedBytes.length;
      }

      if (!ref.mounted) {
        return;
      }

      final isTooLarge = sizeBytes > GeminiClient.maxUploadPdfBytes;
      state = state.copyWith(
        selectedFileName: file.name,
        selectedFileSizeBytes: sizeBytes,
        selectedFilePath: (filePath != null && filePath.isNotEmpty)
            ? filePath
            : null,
        selectedFileBytes: cachedBytes,
        clearError: !isTooLarge,
        errorMessage: isTooLarge
            ? 'PDF exceeds 50 MB limit. Export only this Lektion or a smaller page range.'
            : null,
      );
    } catch (e) {
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        errorMessage: 'Could not open the selected PDF file.',
      );
    }
  }

  void setCreateNewBook(bool createNew) {
    state = state.copyWith(
      createNewBook: createNew,
      lektionNumber: createNew ? 1 : state.lektionNumber,
      clearError: true,
    );
  }

  /// Selects an existing target book and auto-suggests its next Lektion number.
  Future<void> selectExistingBook(int bookId) async {
    state = state.copyWith(
      selectedBookId: bookId,
      createNewBook: false,
      clearError: true,
    );
    final result = await ref
        .read(curriculumRepositoryProvider)
        .getLektionsForBook(bookId);
    if (!ref.mounted || state.selectedBookId != bookId || state.createNewBook) {
      return;
    }
    final lektions = result.valueOrNull;
    if (lektions != null) {
      state = state.copyWith(
        lektionNumber: _computeNextLektionNumber(lektions),
      );
    }
  }

  void setNewBookTitle(String value) {
    state = state.copyWith(newBookTitle: value, clearError: true);
  }

  void setNewBookCefrLevel(String level) {
    state = state.copyWith(newBookCefrLevel: level, clearError: true);
  }

  void setLektionNumber(int number) {
    state = state.copyWith(lektionNumber: number, clearError: true);
  }

  void setStartPage(int? page) {
    state = state.copyWith(
      startPage: page,
      clearStartPage: page == null,
      clearError: true,
    );
  }

  void setEndPage(int? page) {
    state = state.copyWith(
      endPage: page,
      clearEndPage: page == null,
      clearError: true,
    );
  }

  void setTopicHint(String hint) {
    state = state.copyWith(topicHint: hint);
  }

  /// Runs Gemini PDF extraction (inline `<= 15 MB`, Files API `> 15 MB`).
  Future<void> extractLektion() async {
    if (!state.hasPdf) {
      state = state.copyWith(errorMessage: 'Please pick a PDF file first.');
      return;
    }
    if (state.isOversizedPdf) {
      state = state.copyWith(
        errorMessage:
            'PDF exceeds 50 MB limit. Please export only this Lektion.',
      );
      return;
    }
    if (state.createNewBook && state.newBookTitle.trim().isEmpty) {
      state = state.copyWith(
        errorMessage: 'Enter a title for the new textbook.',
      );
      return;
    }
    if (!state.createNewBook && state.selectedBookId == null) {
      state = state.copyWith(errorMessage: 'Select a target textbook first.');
      return;
    }
    if (state.lektionNumber <= 0) {
      state = state.copyWith(
        errorMessage: 'Lektion number must be 1 or greater.',
      );
      return;
    }

    state = state.copyWith(
      stage: state.usesFilesApi
          ? PdfExtractionStage.uploading
          : PdfExtractionStage.analyzing,
      clearError: true,
    );

    Uint8List pdfBytes;
    try {
      if (state.selectedFileBytes != null) {
        pdfBytes = state.selectedFileBytes!;
      } else {
        pdfBytes = await File(state.selectedFilePath!).readAsBytes();
      }
    } catch (_) {
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        stage: PdfExtractionStage.idle,
        errorMessage: 'Could not read the selected PDF bytes from disk.',
      );
      return;
    }

    final result = await ref
        .read(pdfLektionImportServiceProvider)
        .extractLektionFromPdf(
          pdfBytes: pdfBytes,
          fileName: state.selectedFileName ?? 'lektion.pdf',
          lektionNumber: state.lektionNumber,
          startPage: state.startPage,
          endPage: state.endPage,
          topicHint: state.topicHint,
          onStageChanged: (nextStage) {
            if (ref.mounted) {
              state = state.copyWith(stage: nextStage);
            }
          },
        );

    if (!ref.mounted) {
      return;
    }

    result.when(
      success: (draft) {
        state = state.copyWith(
          stage: PdfExtractionStage.ready,
          draft: draft,
          clearError: true,
        );
      },
      failure: (failure) {
        state = state.copyWith(
          stage: PdfExtractionStage.idle,
          errorMessage: failure.message,
        );
      },
    );
  }

  void backToSetup() {
    state = state.copyWith(
      stage: PdfExtractionStage.idle,
      clearDraft: true,
      clearError: true,
    );
  }

  void updateDraftTitle(String title) {
    final currentDraft = state.draft;
    if (currentDraft == null) {
      return;
    }
    state = state.copyWith(draft: currentDraft.copyWith(title: title));
  }

  void updateDraftRoleplay(String scenario) {
    final currentDraft = state.draft;
    if (currentDraft == null) {
      return;
    }
    state = state.copyWith(
      draft: currentDraft.copyWith(roleplayScenario: scenario),
    );
  }

  void removeGrammarTopic(int index) {
    final currentDraft = state.draft;
    if (currentDraft == null ||
        index < 0 ||
        index >= currentDraft.grammarTopics.length) {
      return;
    }
    final nextTopics = List<String>.from(currentDraft.grammarTopics)
      ..removeAt(index);
    state = state.copyWith(
      draft: currentDraft.copyWith(grammarTopics: nextTopics),
    );
  }

  void toggleVocabSelected(int index) {
    final currentDraft = state.draft;
    if (currentDraft == null ||
        index < 0 ||
        index >= currentDraft.vocabulary.length) {
      return;
    }
    final nextVocab = List<ExtractedVocabCandidate>.from(
      currentDraft.vocabulary,
    );
    nextVocab[index] = nextVocab[index].copyWith(
      isSelected: !nextVocab[index].isSelected,
    );
    state = state.copyWith(draft: currentDraft.copyWith(vocabulary: nextVocab));
  }

  void setAllVocabSelected(bool selected) {
    final currentDraft = state.draft;
    if (currentDraft == null) {
      return;
    }
    final nextVocab = currentDraft.vocabulary
        .map((item) => item.copyWith(isSelected: selected))
        .toList();
    state = state.copyWith(draft: currentDraft.copyWith(vocabulary: nextVocab));
  }

  void setAddToLeitner(bool value) {
    state = state.copyWith(addToLeitner: value);
  }

  /// Checks whether the target existing book already contains this Lektion number.
  Future<Lektion?> checkExistingConflict() async {
    final draft = state.draft;
    if (draft == null || state.createNewBook || state.selectedBookId == null) {
      return null;
    }
    final result = await ref
        .read(curriculumRepositoryProvider)
        .findLektionByNumber(
          bookId: state.selectedBookId!,
          number: draft.number,
        );
    return result.valueOrNull;
  }

  /// Persists the reviewed draft into `lektions`, `book_vocab`, FTS5 dictionary,
  /// and optionally Leitner Box 1.
  Future<Result<PdfLektionSaveSummary>> saveDraft({
    required LektionConflictStrategy conflictStrategy,
  }) async {
    final draft = state.draft;
    if (draft == null) {
      return const Err<PdfLektionSaveSummary>(
        ValidationFailure(message: 'Nothing to save yet.'),
      );
    }
    if (draft.title.trim().isEmpty) {
      return const Err<PdfLektionSaveSummary>(
        ValidationFailure(message: 'Lektion title cannot be empty.'),
      );
    }

    state = state.copyWith(stage: PdfExtractionStage.saving, clearError: true);

    final repo = ref.read(curriculumRepositoryProvider);
    int targetBookId;
    if (state.createNewBook) {
      final created = await repo.createCustomBook(
        title: state.newBookTitle,
        cefrLevel: state.newBookCefrLevel,
        setActive: true,
      );
      final createdId = created.valueOrNull;
      if (createdId == null) {
        if (ref.mounted) {
          state = state.copyWith(
            stage: PdfExtractionStage.ready,
            errorMessage: created.failureOrNull?.message,
          );
        }
        return Err<PdfLektionSaveSummary>(created.failureOrNull!);
      }
      targetBookId = createdId;
    } else if (state.selectedBookId != null) {
      targetBookId = state.selectedBookId!;
    } else {
      if (ref.mounted) {
        state = state.copyWith(
          stage: PdfExtractionStage.ready,
          errorMessage: 'Please select a target textbook.',
        );
      }
      return const Err<PdfLektionSaveSummary>(
        ValidationFailure(message: 'Please select a target textbook.'),
      );
    }

    final savedResult = await repo.saveExtractedLektion(
      bookId: targetBookId,
      lektion: draft.toLektionPackEntry(),
      conflictStrategy: conflictStrategy,
      addToLeitner: state.addToLeitner,
      today: DateTime.now(),
    );

    if (!ref.mounted) {
      return savedResult;
    }

    final summary = savedResult.valueOrNull;
    if (summary == null) {
      state = state.copyWith(
        stage: PdfExtractionStage.ready,
        errorMessage: savedResult.failureOrNull?.message,
      );
      return savedResult;
    }

    ref.invalidate(bookControllerProvider);
    ref.invalidate(lektionVocabProvider(summary.lektionId));
    ref.invalidate(todayDashboardProvider);
    ref.invalidate(activeBookLektionsProvider);
    ref.invalidate(dictionaryWordCountProvider);
    if (state.addToLeitner) {
      ref.invalidate(vocabControllerProvider);
    }

    return savedResult;
  }
}

/// Auto-disposed Riverpod provider for the 2-step AI PDF Lektion Importer.
final importPdfLektionControllerProvider =
    NotifierProvider.autoDispose<
      ImportPdfLektionController,
      ImportPdfLektionState
    >(ImportPdfLektionController.new);
