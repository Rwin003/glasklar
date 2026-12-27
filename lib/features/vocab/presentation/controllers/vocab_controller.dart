import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/result.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../data/leitner_repository_impl.dart';
import '../../domain/entities/leitner_card.dart';
import '../../domain/repositories/leitner_repository.dart';

/// Repository provider for offline 5-box Leitner flashcards.
final leitnerRepositoryProvider = Provider<LeitnerRepository>((ref) {
  return LeitnerRepositoryImpl(ref.watch(appDatabaseProvider));
});

/// Active filter selection for browsing the Leitner deck in the Vocab tab.
class VocabFilter {
  const VocabFilter({this.bookId, this.lektionId, this.box});

  final int? bookId;
  final int? lektionId;
  final int? box;

  VocabFilter copyWith({
    int? bookId,
    bool clearBook = false,
    int? lektionId,
    bool clearLektion = false,
    int? box,
    bool clearBox = false,
  }) {
    return VocabFilter(
      bookId: clearBook ? null : (bookId ?? this.bookId),
      lektionId: clearLektion ? null : (lektionId ?? this.lektionId),
      box: clearBox ? null : (box ?? this.box),
    );
  }
}

/// Aggregated state for the Vocab tab's 5-box Leitner dashboard & card list.
class VocabDashboardState {
  const VocabDashboardState({
    required this.boxes,
    required this.cards,
    required this.filter,
  });

  final List<LeitnerBoxSummary> boxes;
  final List<LeitnerCard> cards;
  final VocabFilter filter;

  int get totalCards => boxes.fold(0, (sum, item) => sum + item.totalCount);
  int get totalDue => boxes.fold(0, (sum, item) => sum + item.dueCount);
}

/// Manages 5-box Leitner state, filters, CRUD, and Lektion bulk imports.
class VocabController extends AsyncNotifier<VocabDashboardState> {
  VocabFilter _filter = const VocabFilter();

  @override
  Future<VocabDashboardState> build() async {
    final repo = ref.watch(leitnerRepositoryProvider);
    final todayIso = AppDateUtils.formatIsoDate(DateTime.now());

    final boxesResult = await repo.getBoxSummaries(todayIso);
    final cardsResult = await repo.getCards(
      bookId: _filter.bookId,
      lektionId: _filter.lektionId,
      box: _filter.box,
    );

    return VocabDashboardState(
      boxes: boxesResult.valueOrNull ?? const <LeitnerBoxSummary>[],
      cards: cardsResult.valueOrNull ?? const <LeitnerCard>[],
      filter: _filter,
    );
  }

  void setBoxFilter(int? box) {
    _filter = box == null
        ? _filter.copyWith(clearBox: true)
        : _filter.copyWith(box: box);
    ref.invalidateSelf();
  }

  void setBookFilter(int? bookId) {
    _filter = bookId == null
        ? _filter.copyWith(clearBook: true, clearLektion: true)
        : _filter.copyWith(bookId: bookId, clearLektion: true);
    ref.invalidateSelf();
  }

  void setLektionFilter(int? lektionId) {
    _filter = lektionId == null
        ? _filter.copyWith(clearLektion: true)
        : _filter.copyWith(lektionId: lektionId);
    ref.invalidateSelf();
  }

  void clearFilters() {
    _filter = const VocabFilter();
    ref.invalidateSelf();
  }

  /// Loads due flashcards for a review session (optionally filtered to [box]).
  Future<List<LeitnerCard>> loadDueCards({int? box}) async {
    final todayIso = AppDateUtils.formatIsoDate(DateTime.now());
    final result = await ref
        .read(leitnerRepositoryProvider)
        .getDueCards(todayIso: todayIso, box: box);
    return result.valueOrNull ?? const <LeitnerCard>[];
  }

  /// Applies a right swipe (`known: true`) or left swipe (`known: false`).
  Future<Result<LeitnerCard>> reviewCard({
    required LeitnerCard card,
    required bool known,
  }) async {
    final result = await ref
        .read(leitnerRepositoryProvider)
        .applyReview(card: card, known: known, today: DateTime.now());
    if (result.isSuccess) {
      _refreshAll();
    }
    return result;
  }

  /// Adds a custom flashcard to Box 1 (due today).
  Future<Result<int>> addCustomCard({
    required String word,
    required String persianMeaning,
    String? article,
    String? plural,
    String? verbForms,
    String? exampleDe,
    String? exampleFa,
    int? lektionId,
  }) async {
    final now = DateTime.now();
    final card = LeitnerCard(
      word: word.trim(),
      article: article,
      plural: plural,
      verbForms: verbForms,
      persianMeaning: persianMeaning.trim(),
      exampleDe: exampleDe,
      exampleFa: exampleFa,
      lektionId: lektionId,
      box: 1,
      nextReviewDate: AppDateUtils.formatIsoDate(now),
      createdAt: now.toUtc(),
    );
    final result = await ref.read(leitnerRepositoryProvider).addCard(card);
    if (result.isSuccess) {
      _refreshAll();
    }
    return result;
  }

  /// Updates an existing flashcard.
  Future<Result<void>> updateCard(LeitnerCard updated) async {
    final result = await ref
        .read(leitnerRepositoryProvider)
        .updateCard(updated);
    if (result.isSuccess) {
      _refreshAll();
    }
    return result;
  }

  /// Deletes a flashcard by ID.
  Future<Result<void>> deleteCard(int cardId) async {
    final result = await ref.read(leitnerRepositoryProvider).deleteCard(cardId);
    if (result.isSuccess) {
      _refreshAll();
    }
    return result;
  }

  /// Imports all vocabulary of [lektionId] into Leitner Box 1 (duplicate-safe).
  Future<Result<LeitnerImportResult>> importLektionVocab(int lektionId) async {
    final result = await ref
        .read(leitnerRepositoryProvider)
        .importLektionVocab(lektionId: lektionId, today: DateTime.now());
    if (result.isSuccess) {
      _refreshAll();
    }
    return result;
  }

  void _refreshAll() {
    ref.invalidate(todayDashboardProvider);
    ref.invalidateSelf();
  }
}

/// Provider exposing the Vocab tab's Leitner dashboard and card collection.
final vocabControllerProvider =
    AsyncNotifierProvider<VocabController, VocabDashboardState>(
      VocabController.new,
    );
