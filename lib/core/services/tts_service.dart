import 'package:flutter_tts/flutter_tts.dart';

/// Abstraction for offline German text-to-speech playback.
abstract interface class TtsService {
  /// Speaks [text] in German at the provided [speed] multiplier (`0.7–1.0`).
  Future<void> speak(String text, {double speed = 0.85});

  /// Stops any currently playing speech synthesis.
  Future<void> stop();
}

/// Offline-safe [TtsService] backed by `flutter_tts`.
class FlutterTtsService implements TtsService {
  FlutterTtsService({FlutterTts? flutterTts})
    : _tts = flutterTts ?? FlutterTts();

  final FlutterTts _tts;
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) {
      return;
    }
    try {
      await _tts.setLanguage('de-DE');
      await _tts.awaitSpeakCompletion(false);
      _initialized = true;
    } catch (_) {
      // Missing TTS engine on emulators or desktop tests should never crash the app.
    }
  }

  /// Maps user-facing speed presets (`0.7`, `0.85`, `1.0`) to Android TTS rates.
  ///
  /// Android `flutter_tts` treats `0.5` as normal speaking cadence on most engines.
  static double mapUserSpeedToEngineRate(double speed) {
    final clamped = speed.clamp(0.5, 1.25);
    return (clamped * 0.52).clamp(0.25, 0.7);
  }

  @override
  Future<void> speak(String text, {double speed = 0.85}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    try {
      await _ensureInitialized();
      await _tts.stop();
      await _tts.setSpeechRate(mapUserSpeedToEngineRate(speed));
      await _tts.speak(trimmed);
    } catch (_) {
      // Fail silently when speech engine is unavailable.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      // Fail silently when speech engine is unavailable.
    }
  }
}
