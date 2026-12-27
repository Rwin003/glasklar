import '../../../../core/error/result.dart';
import '../entities/study_session.dart';

/// Repository contract for study sessions and Today dashboard summaries.
abstract interface class StudySessionRepository {
  /// Inserts a completed [session] and returns its generated row ID.
  Future<Result<int>> insertSession(StudySession session);

  /// Returns the total logged seconds on calendar date [isoDate] (`YYYY-MM-DD`).
  Future<Result<int>> getTotalSecondsForDate(String isoDate);

  /// Returns all distinct `YYYY-MM-DD` dates with at least one logged session.
  Future<Result<Set<String>>> getDistinctStudyDates();

  /// Returns sessions whose `date` lies inclusively between [startIso] and [endIso].
  Future<Result<List<StudySession>>> getSessionsForDateRange({
    required String startIso,
    required String endIso,
  });

  /// Returns the exact count of Leitner cards due on or before [todayIso].
  Future<Result<int>> getDueLeitnerCount(String todayIso);

  /// Returns summary metadata for the active textbook and [currentLektionNumber].
  Future<Result<ActiveBookSummary>> getActiveBookSummary(
    int currentLektionNumber,
  );

  /// Returns the ordered list of Lektions belonging to the active textbook.
  Future<Result<List<LektionSummary>>> getActiveBookLektions();

  /// Returns the total number of entries indexed inside `dictionary_fts`.
  Future<Result<int>> getDictionaryWordCount();
}
