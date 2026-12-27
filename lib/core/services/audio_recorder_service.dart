import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../error/failure.dart';
import '../error/result.dart';

/// Raw voice clip captured for native audio submission to Gemini Flash.
class RecordedAudio {
  const RecordedAudio({
    required this.bytes,
    required this.mimeType,
    required this.durationSeconds,
  });

  final Uint8List bytes;
  final String mimeType;
  final int durationSeconds;
}

/// Abstraction over microphone voice recording for easy mocking in tests.
abstract interface class AudioRecorderService {
  Future<bool> hasPermission();
  Future<Result<void>> startRecording();
  Future<Result<RecordedAudio>> stopRecording();
  Future<void> cancelRecording();
  Future<void> dispose();
}

/// Default [AudioRecorderService] backed by the `record` package (`aacLc` `.m4a`).
class RecordAudioService implements AudioRecorderService {
  RecordAudioService({AudioRecorder? recorder})
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  String? _currentPath;
  DateTime? _startedAt;

  @override
  Future<bool> hasPermission() async {
    try {
      return await _recorder.hasPermission();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Result<void>> startRecording() async {
    try {
      final permitted = await _recorder.hasPermission();
      if (!permitted) {
        return const Err<void>(
          ValidationFailure(
            message: 'Microphone permission denied. Allow audio access in Android Settings or use text input.',
          ),
        );
      }

      final tempDir = await getTemporaryDirectory();
      final filePath = p.join(
        tempDir.path,
        'glasklar_voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 24000,
          numChannels: 1,
        ),
        path: filePath,
      );
      _currentPath = filePath;
      _startedAt = DateTime.now();
      return const Success<void>(null);
    } catch (e) {
      return Err<void>(
        StorageFailure(
          message: 'Could not start microphone recording.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<RecordedAudio>> stopRecording() async {
    try {
      final stoppedPath = await _recorder.stop() ?? _currentPath;
      final started = _startedAt;
      _currentPath = null;
      _startedAt = null;

      if (stoppedPath == null || stoppedPath.isEmpty) {
        return const Err<RecordedAudio>(
          StorageFailure(message: 'No audio recording was captured.'),
        );
      }

      final file = File(stoppedPath);
      if (!await file.exists()) {
        return const Err<RecordedAudio>(
          StorageFailure(message: 'Recorded audio file could not be found.'),
        );
      }

      final bytes = await file.readAsBytes();
      final durationSeconds = started == null
          ? 0
          : DateTime.now().difference(started).inSeconds;
      try {
        await file.delete();
      } catch (_) {
        // Ignore temp cleanup failures.
      }

      if (bytes.isEmpty) {
        return const Err<RecordedAudio>(
          ValidationFailure(
            message: 'Recording was empty. Please speak and try again.',
          ),
        );
      }

      return Success<RecordedAudio>(
        RecordedAudio(
          bytes: bytes,
          mimeType: 'audio/mp4',
          durationSeconds: durationSeconds < 1 ? 1 : durationSeconds,
        ),
      );
    } catch (e) {
      return Err<RecordedAudio>(
        StorageFailure(
          message: 'Failed to stop and read audio recording.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<void> cancelRecording() async {
    final path = _currentPath;
    _currentPath = null;
    _startedAt = null;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Ignore cancel errors.
    }
    if (path != null) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Ignore cleanup errors.
      }
    }
  }

  @override
  Future<void> dispose() async {
    await cancelRecording();
    try {
      await _recorder.dispose();
    } catch (_) {
      // Ignore dispose errors.
    }
  }
}
