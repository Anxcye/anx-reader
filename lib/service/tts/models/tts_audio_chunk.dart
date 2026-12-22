import 'dart:typed_data';

/// Represents a single word or sub-sentence alignment boundary within a
/// synthesized audio chunk, used for synchronized karaoke/word-level reading.
class TtsWordBoundary {
  const TtsWordBoundary({
    required this.charStart,
    required this.charEnd,
    required this.offsetMs,
    required this.durationMs,
  });

  final int charStart;
  final int charEnd;
  final int offsetMs;
  final int durationMs;

  Map<String, dynamic> toJson() => {
        'charStart': charStart,
        'charEnd': charEnd,
        'offsetMs': offsetMs,
        'durationMs': durationMs,
      };

  factory TtsWordBoundary.fromJson(Map<String, dynamic> json) =>
      TtsWordBoundary(
        charStart: (json['charStart'] as num?)?.toInt() ?? 0,
        charEnd: (json['charEnd'] as num?)?.toInt() ?? 0,
        offsetMs: (json['offsetMs'] as num?)?.toInt() ?? 0,
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      );
}

/// Unified synthesized audio payload returned by all non-system TTS engines
/// (cloud APIs, self-hosted servers, custom HTTP, and on-device Sherpa-ONNX).
class TtsAudioChunk {
  const TtsAudioChunk({
    required this.bytes,
    this.mimeType = 'audio/mpeg',
    this.duration,
    this.wordBoundaries = const [],
  });

  final Uint8List bytes;
  final String mimeType;
  final Duration? duration;
  final List<TtsWordBoundary> wordBoundaries;

  bool get isEmpty => bytes.isEmpty;
  bool get isNotEmpty => bytes.isNotEmpty;

  /// Encodes mono 32-bit floating-point PCM samples (typically from
  /// `sherpa_onnx`) into a standard 16-bit PCM WAV byte buffer with exact
  /// duration metadata.
  factory TtsAudioChunk.fromFloat32Pcm({
    required Float32List samples,
    required int sampleRate,
    List<TtsWordBoundary> wordBoundaries = const [],
  }) {
    if (samples.isEmpty || sampleRate <= 0) {
      return TtsAudioChunk(
        bytes: Uint8List(0),
        mimeType: 'audio/wav',
        duration: Duration.zero,
      );
    }
    const numChannels = 1;
    const bitsPerSample = 16;
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    final blockAlign = numChannels * (bitsPerSample ~/ 8);
    final dataSize = samples.length * 2;
    final totalSize = 44 + dataSize;

    final buffer = ByteData(totalSize);
    void writeAscii(int offset, String text) {
      for (var i = 0; i < text.length; i++) {
        buffer.setUint8(offset + i, text.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    buffer.setUint16(20, 1, Endian.little); // AudioFormat = PCM
    buffer.setUint16(22, numChannels, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, byteRate, Endian.little);
    buffer.setUint16(32, blockAlign, Endian.little);
    buffer.setUint16(34, bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);

    var writeOffset = 44;
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      final pcm16 = (clamped * 32767.0).round().clamp(-32768, 32767);
      buffer.setInt16(writeOffset, pcm16, Endian.little);
      writeOffset += 2;
    }

    final durationMs = ((samples.length / sampleRate) * 1000).round();
    return TtsAudioChunk(
      bytes: buffer.buffer.asUint8List(),
      mimeType: 'audio/wav',
      duration: Duration(milliseconds: durationMs),
      wordBoundaries: wordBoundaries,
    );
  }

  /// Infers MIME type from magic header bytes when an HTTP backend does not
  /// explicitly declare an audio Content-Type.
  static String detectMimeType(Uint8List bytes, {String? headerContentType}) {
    if (headerContentType != null && headerContentType.isNotEmpty) {
      final normalized = headerContentType.split(';').first.trim().toLowerCase();
      if (normalized.startsWith('audio/')) {
        if (normalized == 'audio/mp3') return 'audio/mpeg';
        return normalized;
      }
    }
    if (bytes.length >= 4) {
      if (bytes[0] == 0x52 &&
          bytes[1] == 0x49 &&
          bytes[2] == 0x46 &&
          bytes[3] == 0x46) {
        return 'audio/wav';
      }
      if (bytes[0] == 0x4F &&
          bytes[1] == 0x67 &&
          bytes[2] == 0x67 &&
          bytes[3] == 0x53) {
        return 'audio/ogg';
      }
      if (bytes[0] == 0x66 &&
          bytes[1] == 0x4C &&
          bytes[2] == 0x61 &&
          bytes[3] == 0x43) {
        return 'audio/flac';
      }
    }
    return 'audio/mpeg';
  }
}
