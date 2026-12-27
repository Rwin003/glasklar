import '../entities/weekly_exam_models.dart';

/// Pure, deterministic grading helpers for Mini-Goethe Weekly Exams.
abstract final class ExamScoringService {
  /// Scores MCQ / True-False responses as a rounded percentage (`0..100`).
  static int scoreQuestions({
    required List<ExamQuestion> questions,
    required Map<int, int> selectedIndices,
  }) {
    if (questions.isEmpty) {
      return 0;
    }
    var correct = 0;
    for (var i = 0; i < questions.length; i++) {
      if (selectedIndices[i] == questions[i].correctIndex) {
        correct++;
      }
    }
    return ((correct / questions.length) * 100).round().clamp(0, 100);
  }

  /// Clamps any nullable numeric AI score cleanly into `0..100`.
  static int clampScore(num? raw) {
    if (raw == null || raw.isNaN) {
      return 0;
    }
    return raw.round().clamp(0, 100);
  }
}
