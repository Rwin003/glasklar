import '../../../../core/error/result.dart';
import '../entities/book_entities.dart';
import '../repositories/curriculum_repository.dart';

/// Domain use case assembling the learner's active curriculum context for AI.
///
/// Returns the active textbook's CEFR level, grammar topics, and key vocabulary
/// from the start of the active book up to [currentLektionNumber], while listing
/// any prior completed books as mastered background knowledge.
class GetStudyCurriculumContext {
  const GetStudyCurriculumContext(this._repository);

  final CurriculumRepository _repository;

  /// Executes the use case for the learner's [currentLektionNumber].
  Future<Result<StudyCurriculumContext>> call({
    required int currentLektionNumber,
  }) {
    return _repository.getStudyCurriculumContext(currentLektionNumber);
  }
}
