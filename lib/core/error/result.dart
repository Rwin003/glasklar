import 'failure.dart';

/// Discriminated union representing either a [Success] value or an [Err] failure.
sealed class Result<T> {
  const Result();

  /// Whether this result holds a success value.
  bool get isSuccess => this is Success<T>;

  /// Returns the contained value if successful, otherwise `null`.
  T? get valueOrNull => switch (this) {
    Success<T>(:final value) => value,
    Err<T>() => null,
  };

  /// Returns the contained [Failure] if unsuccessful, otherwise `null`.
  Failure? get failureOrNull => switch (this) {
    Success<T>() => null,
    Err<T>(:final failure) => failure,
  };

  /// Pattern-matches on both branches and returns a value of type [R].
  R when<R>({
    required R Function(T value) success,
    required R Function(Failure failure) failure,
  }) => switch (this) {
    Success<T>(:final value) => success(value),
    Err<T>(failure: final f) => failure(f),
  };

  /// Transforms the success value while propagating any [Failure].
  Result<R> map<R>(R Function(T value) transform) => switch (this) {
    Success<T>(:final value) => Success<R>(transform(value)),
    Err<T>(:final failure) => Err<R>(failure),
  };
}

/// Represents a successful outcome holding [value].
final class Success<T> extends Result<T> {
  const Success(this.value);

  /// The returned success payload.
  final T value;
}

/// Represents a failed outcome holding a typed [Failure].
final class Err<T> extends Result<T> {
  const Err(this.failure);

  /// The typed failure describing what went wrong.
  final Failure failure;
}
