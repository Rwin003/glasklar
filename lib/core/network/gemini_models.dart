import 'dart:convert';
import 'dart:typed_data';

/// Sealed input content part sent to the Gemini `generateContent` endpoint.
sealed class GeminiPart {
  const GeminiPart();

  /// Serializes this part into the Gemini REST `contents[].parts[]` JSON shape.
  Map<String, Object?> toJson();
}

/// Plain text prompt part.
final class GeminiTextPart extends GeminiPart {
  const GeminiTextPart(this.text);

  /// Text content passed to Gemini.
  final String text;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'text': text};
}

/// Native binary audio input part encoded as base64 `inlineData`.
final class GeminiAudioPart extends GeminiPart {
  const GeminiAudioPart({required this.mimeType, required this.bytes});

  /// Audio MIME type such as `audio/m4a`, `audio/mp4`, or `audio/wav`.
  final String mimeType;

  /// Raw audio bytes recorded from the microphone.
  final Uint8List bytes;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'inlineData': <String, Object?>{
      'mimeType': mimeType,
      'data': base64Encode(bytes),
    },
  };
}

/// Multi-turn conversation content entry sent inside `contents[]`.
class GeminiContent {
  const GeminiContent({required this.role, required this.parts});

  /// Either `'user'` or `'model'`.
  final String role;

  /// Content parts belonging to this turn.
  final List<GeminiPart> parts;

  Map<String, Object?> toJson() => <String, Object?>{
    'role': role,
    'parts': parts.map((part) => part.toJson()).toList(),
  };
}
