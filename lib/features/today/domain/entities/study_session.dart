import 'package:material_ui/material_ui.dart';

/// Categories assigned to logged study sessions for analytics breakdown.
enum StudyCategory {
  book('book', 'Book', Icons.menu_book_rounded),
  vocab('vocab', 'Vocab', Icons.style_rounded),
  speaking('speaking', 'Speaking', Icons.record_voice_over_rounded),
  exam('exam', 'Exam', Icons.fact_check_rounded);

  const StudyCategory(this.storageKey, this.label, this.icon);

  /// Persisted lowercase identifier stored in SQLite and `SharedPreferences`.
  final String storageKey;

  /// Short human-readable label displayed in chips and charts.
  final String label;

  /// Associated Material icon.
  final IconData icon;

  /// Parses a stored key, defaulting to [StudyCategory.book].
  static StudyCategory fromStorageKey(String? key) {
    return StudyCategory.values.firstWhere(
      (category) => category.storageKey == key,
      orElse: () => StudyCategory.book,
    );
  }
}

/// Immutable domain entity representing a completed study session.
class StudySession {
  const StudySession({
    required this.date,
    required this.startedAt,
    required this.durationSeconds,
    required this.category,
    this.id,
  });

  final int? id;

  /// Calendar date key in `YYYY-MM-DD` format.
  final String date;

  /// Session start timestamp (UTC ISO-8601 when persisted).
  final DateTime startedAt;

  /// Total elapsed study duration in seconds.
  final int durationSeconds;

  /// Study focus area tagged to this session.
  final StudyCategory category;
}

/// Summary of the active textbook and current Lektion displayed on Today.
class ActiveBookSummary {
  const ActiveBookSummary({
    required this.bookTitle,
    required this.bookLevel,
    required this.lektionNumber,
    required this.lektionTitle,
    required this.completedCount,
    required this.totalCount,
  });

  final String bookTitle;
  final String bookLevel;
  final int lektionNumber;
  final String lektionTitle;
  final int completedCount;
  final int totalCount;
}

/// Lightweight Lektion item used in Onboarding and Settings pickers.
class LektionSummary {
  const LektionSummary({
    required this.id,
    required this.number,
    required this.title,
    required this.isCompleted,
  });

  final int id;
  final int number;
  final String title;
  final bool isCompleted;
}
