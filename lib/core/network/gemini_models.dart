import 'dart:convert';
import 'dart:typed_data';

/// Metadata for an active Gemini model returned by `GET /v1beta/models`.
class GeminiModelInfo {
  const GeminiModelInfo({required this.id, required this.displayName});

  /// Normalized model identifier without a leading `models/` prefix.
  final String id;

  /// Human-readable display name reported by the Gemini API.
  final String displayName;

  /// Serializes this model metadata for local preference caching.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'displayName': displayName,
  };

  /// Deserializes a cached model metadata JSON map.
  factory GeminiModelInfo.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final rawDisplay = (json['displayName'] as String? ?? '').trim();
    return GeminiModelInfo(
      id: id,
      displayName: rawDisplay.isEmpty ? id : rawDisplay,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is GeminiModelInfo && other.id == id);

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'GeminiModelInfo(id: $id, displayName: $displayName)';
}

/// Metadata returned by the Gemini Files API after uploading a large binary.
class GeminiUploadedFile {
  const GeminiUploadedFile({
    required this.name,
    required this.uri,
    required this.mimeType,
  });

  /// Resource name (for example, `files/abc123`) used for polling and deletion.
  final String name;

  /// Remote file URI referenced inside `file_data.file_uri`.
  final String uri;

  /// MIME type of the uploaded file.
  final String mimeType;
}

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

/// Generic inline binary part (for example, PDFs up to 15 MB) sent as base64 `inline_data`.
final class GeminiInlineDataPart extends GeminiPart {
  const GeminiInlineDataPart({required this.mimeType, required this.bytes});

  /// MIME type such as `application/pdf`.
  final String mimeType;

  /// Raw file bytes encoded as base64 in the request body.
  final Uint8List bytes;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'inline_data': <String, Object?>{
      'mime_type': mimeType,
      'data': base64Encode(bytes),
    },
  };
}

/// Remote Gemini Files API part referencing an uploaded `file_uri`.
final class GeminiFileDataPart extends GeminiPart {
  const GeminiFileDataPart({required this.mimeType, required this.fileUri});

  /// MIME type such as `application/pdf`.
  final String mimeType;

  /// URI returned by the Gemini Files API upload endpoint.
  final String fileUri;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'file_data': <String, Object?>{'mime_type': mimeType, 'file_uri': fileUri},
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
