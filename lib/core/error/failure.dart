/// Sealed hierarchy representing typed application failures.
sealed class Failure {
  const Failure({required this.message, this.cause});

  /// Human-readable description suitable for UI feedback or logging.
  final String message;

  /// Optional underlying exception or error object.
  final Object? cause;

  @override
  String toString() => '$runtimeType(message: $message)';
}

/// Failure originating from local SQLite operations.
final class DatabaseFailure extends Failure {
  const DatabaseFailure({required super.message, super.cause});
}

/// Failure caused by network unavailability or request timeout.
final class NetworkFailure extends Failure {
  const NetworkFailure({required super.message, super.cause});
}

/// Failure returned by the Gemini HTTP API with an HTTP status code.
final class ApiFailure extends Failure {
  const ApiFailure({
    required this.statusCode,
    required super.message,
    super.cause,
  });

  /// HTTP status code returned by the API endpoint.
  final int statusCode;

  @override
  String toString() => 'ApiFailure(statusCode: $statusCode, message: $message)';
}

/// Failure raised when an AI action is attempted without a configured API key.
final class ApiKeyMissingFailure extends Failure {
  const ApiKeyMissingFailure({
    super.message = 'No Gemini API key configured. Add one in Settings to enable AI features.',
  });
}

/// Failure raised when JSON decoding or schema extraction fails.
final class ParseFailure extends Failure {
  const ParseFailure({required super.message, super.cause});
}

/// Failure raised by secure storage or preferences reads/writes.
final class StorageFailure extends Failure {
  const StorageFailure({required super.message, super.cause});
}

/// Failure raised when user input violates domain validation rules.
final class ValidationFailure extends Failure {
  const ValidationFailure({required super.message});
}
