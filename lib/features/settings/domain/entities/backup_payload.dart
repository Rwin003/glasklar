/// Current version of the Glasklar JSON backup/restore schema.
const int kBackupSchemaVersion = 1;

/// Counts returned after successfully restoring a JSON backup archive.
class BackupRestoreSummary {
  const BackupRestoreSummary({
    required this.booksCount,
    required this.leitnerCardsCount,
    required this.studySessionsCount,
    required this.weeklyExamsCount,
    required this.weaknessesCount,
    required this.cachedDictionaryCount,
  });

  final int booksCount;
  final int leitnerCardsCount;
  final int studySessionsCount;
  final int weeklyExamsCount;
  final int weaknessesCount;
  final int cachedDictionaryCount;

  /// Human-readable one-line summary for snackbar feedback.
  String toSummaryMessage() {
    return 'Restored $leitnerCardsCount cards, $studySessionsCount sessions, '
        '$weeklyExamsCount exams, $weaknessesCount weaknesses & '
        '$cachedDictionaryCount cached words.';
  }
}
