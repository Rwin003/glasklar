import 'package:deutschflow/app.dart';
import 'package:deutschflow/core/error/result.dart';
import 'package:deutschflow/core/providers/core_providers.dart';
import 'package:deutschflow/core/services/notification_service.dart';
import 'package:deutschflow/core/services/secure_storage_service.dart';
import 'package:deutschflow/core/theme/app_colors.dart';
import 'package:deutschflow/core/theme/app_theme.dart';
import 'package:deutschflow/core/theme/app_typography.dart';
import 'package:deutschflow/core/utils/german_article_helper.dart';
import 'package:deutschflow/core/widgets/article_badge.dart';
import 'package:deutschflow/core/widgets/bidi_text.dart';
import 'package:deutschflow/core/widgets/floating_glass_nav_bar.dart';
import 'package:deutschflow/core/widgets/glass_card.dart';
import 'package:deutschflow/core/widgets/pinned_glass_header.dart';
import 'package:deutschflow/features/book/domain/entities/book_entities.dart';
import 'package:deutschflow/features/book/domain/entities/curriculum_book_pack.dart';
import 'package:deutschflow/features/book/domain/entities/pdf_lektion_import.dart';
import 'package:deutschflow/features/book/domain/repositories/curriculum_repository.dart';
import 'package:deutschflow/features/book/presentation/controllers/book_controller.dart';
import 'package:deutschflow/features/practice/domain/entities/roleplay_models.dart';
import 'package:deutschflow/features/practice/domain/entities/weekly_exam_models.dart';
import 'package:deutschflow/features/practice/domain/repositories/practice_repository.dart';
import 'package:deutschflow/features/practice/presentation/controllers/practice_providers.dart';
import 'package:deutschflow/features/today/domain/entities/study_session.dart';
import 'package:deutschflow/features/today/domain/repositories/study_session_repository.dart';
import 'package:deutschflow/features/today/presentation/controllers/study_timer_controller.dart';
import 'package:deutschflow/features/today/presentation/widgets/study_category_selector.dart';
import 'package:deutschflow/features/vocab/domain/entities/dictionary_entry.dart';
import 'package:deutschflow/features/vocab/domain/entities/leitner_card.dart';
import 'package:deutschflow/features/vocab/domain/repositories/dictionary_repository.dart';
import 'package:deutschflow/features/vocab/domain/repositories/leitner_repository.dart';
import 'package:deutschflow/features/vocab/presentation/controllers/dictionary_controller.dart';
import 'package:deutschflow/features/vocab/presentation/controllers/vocab_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemorySecureStorage implements KeyValueSecureStorage {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<void> delete({required String key}) async => _values.remove(key);

  @override
  Future<String?> read({required String key}) async => _values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _values[key] = value;
  }
}

class _NoopNotificationService implements NotificationService {
  @override
  Future<void> cancelDailyReview() async {}

  @override
  Future<void> cancelWeeklyExamReminder() async {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> scheduleDailyReview({
    required int hour,
    required int minute,
  }) async {}

  @override
  Future<void> scheduleWeeklyExamReminder() async {}
}

class _FakeStudySessionRepository implements StudySessionRepository {
  @override
  Future<Result<List<LektionSummary>>> getActiveBookLektions() async {
    return const Success<List<LektionSummary>>(<LektionSummary>[
      LektionSummary(
        id: 1,
        number: 1,
        title: 'Was für ein Mensch ist er?',
        isCompleted: false,
      ),
      LektionSummary(
        id: 2,
        number: 2,
        title: 'Meine Wohnung',
        isCompleted: false,
      ),
    ]);
  }

  @override
  Future<Result<ActiveBookSummary>> getActiveBookSummary(
    int currentLektionNumber,
  ) async {
    return Success<ActiveBookSummary>(
      ActiveBookSummary(
        bookTitle: 'Menschen A2.1',
        bookLevel: 'A2.1',
        lektionNumber: currentLektionNumber,
        lektionTitle: 'Was für ein Mensch ist er?',
        completedCount: 1,
        totalCount: 12,
      ),
    );
  }

  @override
  Future<Result<int>> getDictionaryWordCount() async => const Success<int>(0);

  @override
  Future<Result<Set<String>>> getDistinctStudyDates() async =>
      const Success<Set<String>>(<String>{});

  @override
  Future<Result<int>> getDueLeitnerCount(String todayIso) async =>
      const Success<int>(7);

  @override
  Future<Result<List<StudySession>>> getSessionsForDateRange({
    required String startIso,
    required String endIso,
  }) async => const Success<List<StudySession>>(<StudySession>[]);

  @override
  Future<Result<int>> getTotalSecondsForDate(String isoDate) async =>
      const Success<int>(900);

  @override
  Future<Result<int>> insertSession(StudySession session) async =>
      const Success<int>(1);
}

class _FakeCurriculumRepository implements CurriculumRepository {
  @override
  Future<Result<int>> addCustomLektion({
    required int bookId,
    required int number,
    required String title,
    required List<String> grammarTopics,
    required String roleplayScenario,
  }) async => const Success<int>(1);

  @override
  Future<Result<int>> createCustomBook({
    required String title,
    required String cefrLevel,
    bool setActive = true,
  }) async => const Success<int>(2);

  @override
  Future<Result<List<Book>>> getBooks() async =>
      const Success<List<Book>>(<Book>[
        Book(
          id: 1,
          bookKey: 'menschen_a2_1',
          title: 'Menschen A2.1',
          cefrLevel: 'A2.1',
          sortOrder: 1,
          isActive: true,
          completedCount: 1,
          totalCount: 12,
        ),
      ]);

  @override
  Future<Result<Lektion?>> getLektionById(int lektionId) async =>
      const Success<Lektion?>(null);

  @override
  Future<Result<Lektion?>> findLektionByNumber({
    required int bookId,
    required int number,
  }) async => const Success<Lektion?>(null);

  @override
  Future<Result<PdfLektionSaveSummary>> saveExtractedLektion({
    required int bookId,
    required LektionPackEntry lektion,
    required LektionConflictStrategy conflictStrategy,
    required bool addToLeitner,
    required DateTime today,
  }) async => Success<PdfLektionSaveSummary>(
    PdfLektionSaveSummary(
      bookId: bookId,
      lektionId: 1,
      lektionNumber: lektion.number,
      savedVocabCount: lektion.vocabulary.length,
      dictionaryAddedCount: lektion.vocabulary.length,
      leitnerAddedCount: addToLeitner ? lektion.vocabulary.length : 0,
      leitnerSkippedCount: 0,
    ),
  );

  @override
  Future<Result<List<Lektion>>> getLektionsForBook(int bookId) async =>
      const Success<List<Lektion>>(<Lektion>[
        Lektion(
          id: 1,
          bookId: 1,
          number: 1,
          title: 'Was für ein Mensch ist er?',
          grammarTopics: <String>['Nebensätze mit weil'],
          roleplayScenario: '',
          isCompleted: false,
          vocabCount: 6,
        ),
      ]);

  @override
  Future<Result<StudyCurriculumContext>> getStudyCurriculumContext(
    int currentLektionNumber,
  ) async => const Success<StudyCurriculumContext>(
    StudyCurriculumContext(
      activeBookTitle: 'Menschen A2.1',
      cefrLevel: 'A2.1',
      currentLektionNumber: 1,
      grammarTopics: <String>[],
      keyVocabulary: <String>[],
      masteredPriorBooks: <String>[],
    ),
  );

  @override
  Future<Result<List<BookVocabItem>>> getVocabForLektion(int lektionId) async =>
      const Success<List<BookVocabItem>>(<BookVocabItem>[]);

  @override
  Future<Result<int>> importBookPack(
    CurriculumBookPack pack, {
    bool setActive = true,
  }) async => const Success<int>(2);

  @override
  Future<Result<int>> setActiveBook(int bookId) async => const Success<int>(1);

  @override
  Future<Result<void>> setLektionCompleted({
    required int lektionId,
    required bool isCompleted,
  }) async => const Success<void>(null);

  @override
  Future<Result<void>> updateBook({
    required int bookId,
    required String title,
    required String cefrLevel,
  }) async => const Success<void>(null);

  @override
  Future<Result<int?>> deleteBook(int bookId) async =>
      const Success<int?>(null);

  @override
  Future<Result<void>> deleteLektion(int lektionId) async =>
      const Success<void>(null);
}

class _FakeLeitnerRepository implements LeitnerRepository {
  @override
  Future<Result<int>> addCard(LeitnerCard card) async => const Success<int>(1);

  @override
  Future<Result<LeitnerCard>> applyReview({
    required LeitnerCard card,
    required bool known,
    required DateTime today,
  }) async => Success<LeitnerCard>(card);

  @override
  Future<Result<void>> deleteCard(int cardId) async =>
      const Success<void>(null);

  @override
  Future<Result<List<LeitnerBoxSummary>>> getBoxSummaries(
    String todayIso,
  ) async => const Success<List<LeitnerBoxSummary>>(<LeitnerBoxSummary>[
    LeitnerBoxSummary(box: 1, intervalDays: 1, totalCount: 3, dueCount: 2),
    LeitnerBoxSummary(box: 2, intervalDays: 3, totalCount: 0, dueCount: 0),
    LeitnerBoxSummary(box: 3, intervalDays: 7, totalCount: 0, dueCount: 0),
    LeitnerBoxSummary(box: 4, intervalDays: 14, totalCount: 0, dueCount: 0),
    LeitnerBoxSummary(box: 5, intervalDays: 30, totalCount: 0, dueCount: 0),
  ]);

  @override
  Future<Result<List<LeitnerCard>>> getCards({
    int? bookId,
    int? lektionId,
    int? box,
  }) async => const Success<List<LeitnerCard>>(<LeitnerCard>[]);

  @override
  Future<Result<List<LeitnerCard>>> getDueCards({
    required String todayIso,
    int? box,
  }) async => const Success<List<LeitnerCard>>(<LeitnerCard>[]);

  @override
  Future<Result<LeitnerImportResult>> importLektionVocab({
    required int lektionId,
    required DateTime today,
  }) async => const Success<LeitnerImportResult>(
    LeitnerImportResult(addedCount: 6, skippedCount: 0),
  );

  @override
  Future<Result<void>> updateCard(LeitnerCard card) async =>
      const Success<void>(null);
}

class _FakeDictionaryRepository implements DictionaryRepository {
  @override
  Future<Result<int>> addEntryToLeitner(
    DictionaryEntry entry, {
    required DateTime today,
  }) async => const Success<int>(1);

  @override
  Future<Result<int>> getEntryCount() async => const Success<int>(340);

  @override
  Future<Result<DictionaryImportResult>> importExternalSqliteDb(
    String filePath,
  ) async => const Success<DictionaryImportResult>(
    DictionaryImportResult(addedCount: 0, skippedCount: 0),
  );

  @override
  Future<Result<DictionaryEntry>> lookupWithAiAndCache(String query) async =>
      Success<DictionaryEntry>(
        DictionaryEntry(
          word: query,
          persianMeaning: 'معنی آزمایشی',
          source: DictionarySource.aiCache,
          updatedAt: DateTime.utc(2026, 12, 27),
        ),
      );

  @override
  Future<Result<List<DictionaryEntry>>> searchOffline(
    String query, {
    int limit = 40,
  }) async => Success<List<DictionaryEntry>>(<DictionaryEntry>[
    DictionaryEntry(
      id: 1,
      word: 'Bahnhof',
      article: 'der',
      plural: 'die Bahnhöfe',
      persianMeaning: 'ایستگاه قطار',
      source: DictionarySource.starter,
      updatedAt: DateTime.utc(2026, 12, 27),
    ),
  ]);

  @override
  Future<Result<int>> upsertEntry(DictionaryEntry entry) async =>
      const Success<int>(1);
}

class _FakePracticeRepository implements PracticeRepository {
  @override
  Future<Result<List<WeeklyExamRecord>>> getAllExams() async =>
      const Success<List<WeeklyExamRecord>>(<WeeklyExamRecord>[]);

  @override
  Future<Result<List<WeaknessRecord>>> getRankedWeaknesses() async =>
      const Success<List<WeaknessRecord>>(<WeaknessRecord>[]);

  @override
  Future<Result<List<WeeklyExamRecord>>> getRecentExams({
    int limit = 10,
  }) async => const Success<List<WeeklyExamRecord>>(<WeeklyExamRecord>[]);

  @override
  Future<Result<LeitnerImportResult>> importSuggestedVocabToLeitner(
    List<SuggestedVocab> vocabItems, {
    required DateTime today,
  }) async => const Success<LeitnerImportResult>(
    LeitnerImportResult(addedCount: 0, skippedCount: 0),
  );

  @override
  Future<Result<int>> insertExam(WeeklyExamRecord exam) async =>
      const Success<int>(1);

  @override
  Future<Result<void>> resolveWeakness(int weaknessId) async =>
      const Success<void>(null);

  @override
  Future<Result<void>> upsertWeaknesses(
    List<DetectedWeakness> weaknesses, {
    required DateTime today,
  }) async => const Success<void>(null);
}

void main() {
  setUp(() {
    AppTypography.useGoogleFonts = false;
  });

  testWidgets('renders GlassCard, ArticleBadge colors, and BiDi isolation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: const Scaffold(
          body: Column(
            children: <Widget>[
              GlassCard(child: GermanText('der Bahnhof')),
              TranslucentListCard(child: PersianText('ایستگاه قطار')),
              Row(
                children: <Widget>[
                  ArticleBadge(article: GermanArticle.der),
                  ArticleBadge(article: GermanArticle.die),
                  ArticleBadge(article: GermanArticle.das),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('der Bahnhof'), findsOneWidget);
    expect(find.text('ایستگاه قطار'), findsOneWidget);

    final germanDir = tester.widget<Directionality>(
      find
          .ancestor(
            of: find.text('der Bahnhof'),
            matching: find.byType(Directionality),
          )
          .first,
    );
    expect(germanDir.textDirection, TextDirection.ltr);

    final persianDir = tester.widget<Directionality>(
      find
          .ancestor(
            of: find.text('ایستگاه قطار'),
            matching: find.byType(Directionality),
          )
          .first,
    );
    expect(persianDir.textDirection, TextDirection.rtl);

    expect(GermanArticle.der.color, AppColors.articleDer);
    expect(GermanArticle.die.color, AppColors.articleDie);
    expect(GermanArticle.das.color, AppColors.articleDas);
  });

  testWidgets('Onboarding Step 1 skips cleanly to Step 2', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_completed': false,
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureStorageServiceProvider.overrideWithValue(
            SecureStorageService(_InMemorySecureStorage()),
          ),
          notificationServiceProvider.overrideWithValue(
            _NoopNotificationService(),
          ),
          studySessionRepositoryProvider.overrideWithValue(
            _FakeStudySessionRepository(),
          ),
        ],
        child: const DeutschFlowApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Connect Gemini AI'), findsOneWidget);
    expect(find.text('Skip / Offline Mode'), findsOneWidget);

    await tester.tap(find.text('Skip / Offline Mode'));
    await tester.pumpAndSettle();

    expect(find.text('Where are you in Menschen A2.1?'), findsOneWidget);
    expect(find.text('Was für ein Mensch ist er?'), findsOneWidget);
  });

  testWidgets('MainShell displays strictly 4 tabs and switches cleanly', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding_completed': true,
      'daily_goal_minutes': 30,
      'current_lektion_number': 1,
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureStorageServiceProvider.overrideWithValue(
            SecureStorageService(_InMemorySecureStorage()),
          ),
          notificationServiceProvider.overrideWithValue(
            _NoopNotificationService(),
          ),
          studySessionRepositoryProvider.overrideWithValue(
            _FakeStudySessionRepository(),
          ),
          curriculumRepositoryProvider.overrideWithValue(
            _FakeCurriculumRepository(),
          ),
          leitnerRepositoryProvider.overrideWithValue(_FakeLeitnerRepository()),
          dictionaryRepositoryProvider.overrideWithValue(
            _FakeDictionaryRepository(),
          ),
          practiceRepositoryProvider.overrideWithValue(
            _FakePracticeRepository(),
          ),
        ],
        child: const DeutschFlowApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Strict 4-tab bar check
    final navBar = find.byType(FloatingGlassNavBar);
    expect(navBar, findsOneWidget);
    expect(
      find.descendant(of: navBar, matching: find.text('Today')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Book')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Practice')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Vocab')),
      findsOneWidget,
    );
    expect(FloatingGlassNavBar.items, hasLength(4));

    // Today tab shows mocked due count & active book (scroll QuickResume into view on 800x600 test viewport)
    expect(find.text('7 cards due today'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Menschen A2.1'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Menschen A2.1'), findsOneWidget);

    // Switch to Book tab
    await tester.tap(find.descendant(of: navBar, matching: find.text('Book')));
    await tester.pumpAndSettle();
    expect(find.text('Was für ein Mensch ist er?'), findsOneWidget);

    // Switch to Practice tab
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Practice')),
    );
    await tester.pumpAndSettle();
    expect(find.text('AI Voice Roleplay'), findsOneWidget);
    expect(find.text('Weekly Exam (Mini-Goethe)'), findsOneWidget);

    // Switch to Vocab tab
    await tester.tap(find.descendant(of: navBar, matching: find.text('Vocab')));
    await tester.pumpAndSettle();
    expect(find.text('5-Box Leitner SRS'), findsOneWidget);
    expect(find.byType(PinnedGlassHeader), findsWidgets);

    // Typing in the pinned dictionary search bar swaps to FTS5 search results.
    await tester.enterText(find.byType(TextField), 'Bahnh');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Bahnhof'), findsOneWidget);
    expect(find.text('ایستگاه قطار'), findsOneWidget);
  });

  testWidgets('StudyCategorySelector shows Book, Vocab, and glass More menu', (
    tester,
  ) async {
    StudyCategory selected = StudyCategory.book;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: StudyCategorySelector(
                  selectedCategory: selected,
                  onSelected: (next) => setState(() => selected = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Single row shows Book, Vocab, and More — no Speaking/Exam initially visible.
    expect(find.text('Book'), findsOneWidget);
    expect(find.text('Vocab'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('Speaking'), findsNothing);
    expect(find.text('Exam'), findsNothing);

    // Open glass More popover.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Speaking'), findsOneWidget);
    expect(find.text('Exam'), findsOneWidget);

    // Selecting Speaking dismisses menu and updates the 3rd pill label.
    await tester.tap(find.text('Speaking'));
    await tester.pumpAndSettle();
    expect(selected, StudyCategory.speaking);
    expect(find.text('Speaking'), findsOneWidget);
    expect(find.text('More'), findsNothing);
    expect(find.text('Exam'), findsNothing);
  });
}
