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
import 'package:deutschflow/features/today/domain/entities/study_session.dart';
import 'package:deutschflow/features/today/domain/repositories/study_session_repository.dart';
import 'package:deutschflow/features/today/presentation/controllers/study_timer_controller.dart';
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
    expect(find.text('Menschen A2.1 Curriculum'), findsOneWidget);

    // Switch to Practice tab
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Practice')),
    );
    await tester.pumpAndSettle();
    expect(find.text('AI Roleplay & Mini-Goethe Exam'), findsOneWidget);

    // Switch to Vocab tab
    await tester.tap(find.descendant(of: navBar, matching: find.text('Vocab')));
    await tester.pumpAndSettle();
    expect(find.text('Dictionary & 5-Box Leitner'), findsOneWidget);
  });
}
