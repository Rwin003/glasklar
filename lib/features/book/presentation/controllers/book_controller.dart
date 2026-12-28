import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../../vocab/presentation/controllers/vocab_controller.dart';
import '../../data/curriculum_repository_impl.dart';
import '../../domain/entities/book_entities.dart';
import '../../domain/entities/curriculum_book_pack.dart';
import '../../domain/repositories/curriculum_repository.dart';
import '../../domain/usecases/get_study_curriculum_context.dart';

/// Repository provider for multi-book curriculum storage.
final curriculumRepositoryProvider = Provider<CurriculumRepository>((ref) {
  return CurriculumRepositoryImpl(ref.watch(appDatabaseProvider));
});

/// Domain use case provider returning the learner's active AI prompt context.
final getStudyCurriculumContextProvider = Provider<GetStudyCurriculumContext>((
  ref,
) {
  return GetStudyCurriculumContext(ref.watch(curriculumRepositoryProvider));
});

/// Aggregated state powering the Book tab.
class BookTabState {
  const BookTabState({
    required this.books,
    required this.activeBook,
    required this.lektions,
    required this.currentLektionNumber,
  });

  final List<Book> books;
  final Book? activeBook;
  final List<Lektion> lektions;
  final int currentLektionNumber;
}

/// Manages active textbook selection, Lektion progress, and pack imports.
class BookController extends AsyncNotifier<BookTabState> {
  @override
  Future<BookTabState> build() async {
    final repo = ref.watch(curriculumRepositoryProvider);
    final prefs = ref.watch(preferencesServiceProvider);

    final booksResult = await repo.getBooks();
    final books = booksResult.valueOrNull ?? const <Book>[];
    final activeBook = books.isEmpty
        ? null
        : books.firstWhere((book) => book.isActive, orElse: () => books.first);

    final lektions = activeBook == null
        ? const <Lektion>[]
        : (await repo.getLektionsForBook(activeBook.id)).valueOrNull ??
              const <Lektion>[];

    var currentLektion = prefs.currentLektionNumber;
    if (lektions.isNotEmpty &&
        !lektions.any((lektion) => lektion.number == currentLektion)) {
      currentLektion = lektions.first.number;
    }

    return BookTabState(
      books: books,
      activeBook: activeBook,
      lektions: lektions,
      currentLektionNumber: currentLektion,
    );
  }

  /// Switches the active textbook and updates the user's current Lektion.
  Future<void> selectBook(int bookId) async {
    final repo = ref.read(curriculumRepositoryProvider);
    final result = await repo.setActiveBook(bookId);
    final firstLektion = result.valueOrNull;
    if (firstLektion != null) {
      await ref
          .read(preferencesServiceProvider)
          .setCurrentLektionNumber(firstLektion);
    }
    _invalidateRelated();
    ref.invalidateSelf();
  }

  /// Sets [lektionNumber] as the learner's active "Current Lektion".
  Future<void> setCurrentLektion(int lektionNumber) async {
    await ref
        .read(preferencesServiceProvider)
        .setCurrentLektionNumber(lektionNumber);
    _invalidateRelated();
    ref.invalidateSelf();
  }

  /// Toggles completion status for [lektion].
  Future<void> toggleLektionCompleted(Lektion lektion) async {
    await ref
        .read(curriculumRepositoryProvider)
        .setLektionCompleted(
          lektionId: lektion.id,
          isCompleted: !lektion.isCompleted,
        );
    _invalidateRelated();
    ref.invalidateSelf();
  }

  /// Creates a custom textbook in-app and switches to it.
  Future<Result<int>> createCustomBook({
    required String title,
    required String cefrLevel,
  }) async {
    final result = await ref
        .read(curriculumRepositoryProvider)
        .createCustomBook(title: title, cefrLevel: cefrLevel);
    if (result.isSuccess) {
      await ref.read(preferencesServiceProvider).setCurrentLektionNumber(1);
      _invalidateRelated();
      ref.invalidateSelf();
    }
    return result;
  }

  /// Adds a custom Lektion to the currently active textbook.
  Future<Result<int>> addCustomLektion({
    required int bookId,
    required int number,
    required String title,
    required List<String> grammarTopics,
    required String roleplayScenario,
  }) async {
    final result = await ref
        .read(curriculumRepositoryProvider)
        .addCustomLektion(
          bookId: bookId,
          number: number,
          title: title,
          grammarTopics: grammarTopics,
          roleplayScenario: roleplayScenario,
        );
    if (result.isSuccess) {
      _invalidateRelated();
      ref.invalidateSelf();
    }
    return result;
  }

  /// Updates the title and CEFR level of an existing textbook.
  Future<Result<void>> updateBook({
    required int bookId,
    required String title,
    required String cefrLevel,
  }) async {
    final result = await ref
        .read(curriculumRepositoryProvider)
        .updateBook(bookId: bookId, title: title, cefrLevel: cefrLevel);
    if (result.isSuccess) {
      _invalidateRelated();
      ref.invalidateSelf();
    }
    return result;
  }

  /// Deletes a textbook (including pre-seeded books) and switches to another
  /// remaining book if available.
  Future<Result<int?>> deleteBook(int bookId) async {
    final result = await ref
        .read(curriculumRepositoryProvider)
        .deleteBook(bookId);
    if (result.isSuccess) {
      final newActiveId = result.valueOrNull;
      if (newActiveId != null) {
        final lektions =
            (await ref
                    .read(curriculumRepositoryProvider)
                    .getLektionsForBook(newActiveId))
                .valueOrNull ??
            const <Lektion>[];
        if (lektions.isNotEmpty) {
          await ref
              .read(preferencesServiceProvider)
              .setCurrentLektionNumber(lektions.first.number);
        }
      }
      _invalidateRelated();
      ref.invalidate(vocabControllerProvider);
      ref.invalidateSelf();
    }
    return result;
  }

  /// Deletes an individual Lektion while keeping Leitner flashcards intact.
  Future<Result<void>> deleteLektion(int lektionId) async {
    final result = await ref
        .read(curriculumRepositoryProvider)
        .deleteLektion(lektionId);
    if (result.isSuccess) {
      _invalidateRelated();
      ref.invalidate(vocabControllerProvider);
      ref.invalidateSelf();
    }
    return result;
  }

  /// Opens the native file picker to import and validate a `.json` book pack.
  Future<Result<CurriculumBookPack>> pickAndImportBookPack() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
      );
      if (file == null) {
        return const Err<CurriculumBookPack>(
          ValidationFailure(message: 'Import cancelled.'),
        );
      }

      final bytes = await file.readAsBytes();
      final rawJson = utf8.decode(bytes);
      return await importBookPackJson(rawJson);
    } catch (e) {
      return Err<CurriculumBookPack>(
        StorageFailure(
          message: 'Could not read the selected JSON file.',
          cause: e,
        ),
      );
    }
  }

  /// Validates and imports a raw JSON string as a [CurriculumBookPack].
  Future<Result<CurriculumBookPack>> importBookPackJson(String rawJson) async {
    final parsed = CurriculumBookPack.parseJsonString(rawJson);
    final pack = parsed.valueOrNull;
    if (pack == null) {
      return Err<CurriculumBookPack>(parsed.failureOrNull!);
    }

    final imported = await ref
        .read(curriculumRepositoryProvider)
        .importBookPack(pack, setActive: true);
    if (!imported.isSuccess) {
      return Err<CurriculumBookPack>(imported.failureOrNull!);
    }

    if (pack.lektions.isNotEmpty) {
      await ref
          .read(preferencesServiceProvider)
          .setCurrentLektionNumber(pack.lektions.first.number);
    }
    _invalidateRelated();
    ref.invalidateSelf();
    return Success<CurriculumBookPack>(pack);
  }

  void _invalidateRelated() {
    ref.invalidate(todayDashboardProvider);
    ref.invalidate(activeBookLektionsProvider);
  }
}

/// Provider exposing the active textbook and Lektions state.
final bookControllerProvider =
    AsyncNotifierProvider<BookController, BookTabState>(BookController.new);

/// Loads vocabulary items for a specific [lektionId].
final lektionVocabProvider = FutureProvider.family<List<BookVocabItem>, int>((
  ref,
  lektionId,
) async {
  final result = await ref
      .watch(curriculumRepositoryProvider)
      .getVocabForLektion(lektionId);
  return result.valueOrNull ?? const <BookVocabItem>[];
});
