import '../domain/entities/study_session.dart';

/// Serialization helper translating between SQLite rows and [StudySession].
abstract final class StudySessionDto {
  static Map<String, Object?> toMap(StudySession session) {
    return <String, Object?>{
      if (session.id != null) 'id': session.id,
      'date': session.date,
      'started_at': session.startedAt.toUtc().toIso8601String(),
      'duration_seconds': session.durationSeconds,
      'category': session.category.storageKey,
    };
  }

  static StudySession fromMap(Map<String, Object?> map) {
    return StudySession(
      id: map['id'] as int?,
      date: map['date'] as String? ?? '',
      startedAt:
          DateTime.tryParse(map['started_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      durationSeconds: map['duration_seconds'] as int? ?? 0,
      category: StudyCategory.fromStorageKey(map['category'] as String?),
    );
  }
}
