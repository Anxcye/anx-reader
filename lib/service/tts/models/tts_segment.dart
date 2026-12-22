import 'dart:typed_data';

import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_sentence.dart';

class TtsSegment {
  TtsSegment({required this.sentence});

  final TtsSentence sentence;
  TtsAudioChunk? chunk;
  bool isSilent = false;
  String? errorMessage;
  int fetchVersion =
      0; // Version to track if audio was fetched with current settings

  Uint8List? get audio => chunk?.bytes;

  set audio(Uint8List? bytes) {
    if (bytes == null) {
      chunk = null;
    } else {
      chunk = TtsAudioChunk(
        bytes: bytes,
        mimeType: TtsAudioChunk.detectMimeType(bytes),
      );
    }
  }

  bool get isReady => isSilent || (chunk != null && chunk!.isNotEmpty);
}
