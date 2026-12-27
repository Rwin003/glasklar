import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/storage_keys.dart';
import '../error/failure.dart';
import '../error/result.dart';

/// Abstraction over secure key-value storage for easy mocking in tests.
abstract interface class KeyValueSecureStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

/// Default [KeyValueSecureStorage] backed by [FlutterSecureStorage].
class FlutterKeyValueSecureStorage implements KeyValueSecureStorage {
  FlutterKeyValueSecureStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) {
    return _storage.read(key: key);
  }

  @override
  Future<void> write({required String key, required String value}) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<void> delete({required String key}) {
    return _storage.delete(key: key);
  }
}

/// Stores and retrieves sensitive credentials exclusively via secure storage.
class SecureStorageService {
  const SecureStorageService(this._storage);

  final KeyValueSecureStorage _storage;

  /// Reads the saved Gemini API key, returning `null` if unset or blank.
  Future<String?> readGeminiApiKey() async {
    try {
      final value = await _storage.read(key: StorageKeys.geminiApiKey);
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  /// Persists [apiKey] securely. Empty strings clear the stored key.
  Future<Result<void>> writeGeminiApiKey(String apiKey) async {
    try {
      final trimmed = apiKey.trim();
      if (trimmed.isEmpty) {
        await _storage.delete(key: StorageKeys.geminiApiKey);
      } else {
        await _storage.write(key: StorageKeys.geminiApiKey, value: trimmed);
      }
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        StorageFailure(
          message: 'Could not save the API key securely.',
          cause: e,
        ),
      );
    }
  }

  /// Deletes the saved Gemini API key.
  Future<Result<void>> deleteGeminiApiKey() async {
    try {
      await _storage.delete(key: StorageKeys.geminiApiKey);
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        StorageFailure(
          message: 'Could not remove the saved API key.',
          cause: e,
        ),
      );
    }
  }

  /// Returns `true` when a non-empty Gemini API key is stored.
  Future<bool> hasGeminiApiKey() async {
    final key = await readGeminiApiKey();
    return key != null && key.isNotEmpty;
  }
}
