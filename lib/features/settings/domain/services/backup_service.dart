import '../../../../core/error/result.dart';
import '../entities/backup_payload.dart';

/// Contract for exporting and restoring non-secret user study progress as JSON.
abstract interface class BackupService {
  /// Exports study progress, cached AI dictionary entries, and preferences as JSON.
  ///
  /// Sensitive secrets such as the Gemini API key are **never** included.
  Future<Result<String>> exportBackupJson();

  /// Validates and restores a JSON backup archive transactionally.
  Future<Result<BackupRestoreSummary>> restoreBackupJson(String rawJson);
}
