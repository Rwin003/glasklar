import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../data/practice_ai_service.dart';
import '../../data/practice_repository_impl.dart';
import '../../domain/entities/weekly_exam_models.dart';
import '../../domain/repositories/practice_repository.dart';

/// Repository provider for persisted Weekly Exams and Weaknesses.
final practiceRepositoryProvider = Provider<PracticeRepository>((ref) {
  return PracticeRepositoryImpl(ref.watch(appDatabaseProvider));
});

/// Gemini AI service provider for Roleplay and 4-skill Weekly Exam tasks.
final practiceAiServiceProvider = Provider<PracticeAiService>((ref) {
  return PracticeAiService(
    geminiClient: ref.watch(geminiClientProvider),
    secureStorage: ref.watch(secureStorageServiceProvider),
    preferences: ref.watch(preferencesServiceProvider),
  );
});

/// Most recent Mini-Goethe Weekly Exams shown on the Practice tab.
final recentExamsProvider = FutureProvider<List<WeeklyExamRecord>>((ref) async {
  final result = await ref
      .watch(practiceRepositoryProvider)
      .getRecentExams(limit: 5);
  return result.valueOrNull ?? const <WeeklyExamRecord>[];
});

/// All recurring grammar/phrasing weaknesses ranked by occurrence count.
final rankedWeaknessesProvider = FutureProvider<List<WeaknessRecord>>((
  ref,
) async {
  final result = await ref
      .watch(practiceRepositoryProvider)
      .getRankedWeaknesses();
  return result.valueOrNull ?? const <WeaknessRecord>[];
});
