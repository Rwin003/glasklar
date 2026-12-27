import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/error/result.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../../data/dictionary_repository_impl.dart';
import '../../domain/entities/dictionary_entry.dart';
import '../../domain/repositories/dictionary_repository.dart';
import 'vocab_controller.dart';

/// Repository provider for the hybrid SQLite FTS5 + Gemini cached dictionary.
final dictionaryRepositoryProvider = Provider<DictionaryRepository>((ref) {
  return DictionaryRepositoryImpl(
    appDatabase: ref.watch(appDatabaseProvider),
    geminiClient: ref.watch(geminiClientProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
    preferences: ref.watch(preferencesServiceProvider),
  );
});

/// Immutable UI state driving the Vocab tab's top dictionary search flow.
class DictionarySearchState {
  const DictionarySearchState({
    this.query = '',
    this.results = const <DictionaryEntry>[],
    this.isSearching = false,
    this.isAiLoading = false,
    this.aiErrorMessage,
    this.isOfflineNoKey = false,
    this.hasSearched = false,
  });

  final String query;
  final List<DictionaryEntry> results;
  final bool isSearching;
  final bool isAiLoading;
  final String? aiErrorMessage;
  final bool isOfflineNoKey;
  final bool hasSearched;

  bool get isActive => query.trim().isNotEmpty;

  DictionarySearchState copyWith({
    String? query,
    List<DictionaryEntry>? results,
    bool? isSearching,
    bool? isAiLoading,
    String? aiErrorMessage,
    bool clearAiError = false,
    bool? isOfflineNoKey,
    bool? hasSearched,
  }) {
    return DictionarySearchState(
      query: query ?? this.query,
      results: results ?? this.results,
      isSearching: isSearching ?? this.isSearching,
      isAiLoading: isAiLoading ?? this.isAiLoading,
      aiErrorMessage: clearAiError
          ? null
          : (aiErrorMessage ?? this.aiErrorMessage),
      isOfflineNoKey: isOfflineNoKey ?? this.isOfflineNoKey,
      hasSearched: hasSearched ?? this.hasSearched,
    );
  }
}

/// Manages debounced offline FTS5 queries, Gemini AI Deep Lookup, and Leitner add.
class DictionaryController extends Notifier<DictionarySearchState> {
  Timer? _debounce;
  int _searchGeneration = 0;

  @override
  DictionarySearchState build() {
    ref.onDispose(() {
      _debounce?.cancel();
    });
    return const DictionarySearchState();
  }

  /// Updates the search query and triggers a debounced offline FTS5 lookup.
  void onQueryChanged(String rawQuery) {
    _debounce?.cancel();
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      _searchGeneration++;
      state = const DictionarySearchState();
      return;
    }

    state = state.copyWith(
      query: rawQuery,
      isSearching: true,
      clearAiError: true,
      isOfflineNoKey: false,
    );

    final generation = ++_searchGeneration;
    _debounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(_executeOfflineSearch(trimmed, generation));
    });
  }

  Future<void> _executeOfflineSearch(String query, int generation) async {
    final result = await ref
        .read(dictionaryRepositoryProvider)
        .searchOffline(query);
    if (!ref.mounted || generation != _searchGeneration) {
      return;
    }

    result.when(
      success: (entries) {
        state = state.copyWith(
          results: entries,
          isSearching: false,
          hasSearched: true,
        );
      },
      failure: (failure) {
        state = state.copyWith(
          results: const <DictionaryEntry>[],
          isSearching: false,
          hasSearched: true,
          aiErrorMessage: failure.message,
        );
      },
    );
  }

  /// Clears the search bar and returns cleanly to the 5-Box Leitner dashboard.
  void clearQuery() {
    _debounce?.cancel();
    _searchGeneration++;
    state = const DictionarySearchState();
  }

  /// Invokes Gemini AI Deep Lookup for the active query and caches it locally.
  Future<Result<DictionaryEntry>> runAiDeepLookup() async {
    final query = state.query.trim();
    if (query.isEmpty) {
      return const Err<DictionaryEntry>(
        ValidationFailure(message: 'Enter a word to look up with Gemini AI.'),
      );
    }

    state = state.copyWith(
      isAiLoading: true,
      clearAiError: true,
      isOfflineNoKey: false,
    );

    final result = await ref
        .read(dictionaryRepositoryProvider)
        .lookupWithAiAndCache(query);

    if (!ref.mounted) {
      return result;
    }

    result.when(
      success: (entry) {
        final deduped = <DictionaryEntry>[
          entry,
          ...state.results.where(
            (existing) =>
                !(existing.word.toLowerCase() == entry.word.toLowerCase() &&
                    (existing.article ?? '') == (entry.article ?? '')),
          ),
        ];
        state = state.copyWith(
          isAiLoading: false,
          results: deduped,
          hasSearched: true,
          clearAiError: true,
          isOfflineNoKey: false,
        );
        ref.invalidate(dictionaryWordCountProvider);
      },
      failure: (failure) {
        state = state.copyWith(
          isAiLoading: false,
          isOfflineNoKey: failure is ApiKeyMissingFailure,
          aiErrorMessage: failure.message,
        );
      },
    );

    return result;
  }

  /// Adds a dictionary [entry] directly to Leitner Box 1 (duplicate-safe).
  Future<Result<int>> addToLeitner(DictionaryEntry entry) async {
    final result = await ref
        .read(dictionaryRepositoryProvider)
        .addEntryToLeitner(entry, today: DateTime.now());
    if (result.isSuccess) {
      ref.invalidate(vocabControllerProvider);
      ref.invalidate(todayDashboardProvider);
    }
    return result;
  }
}

/// Provider exposing the hybrid dictionary search state and actions.
final dictionaryControllerProvider =
    NotifierProvider<DictionaryController, DictionarySearchState>(
      DictionaryController.new,
    );
