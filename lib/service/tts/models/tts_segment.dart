import 'dart:typed_data';

import 'package:anx_reader/service/book_content/models.dart';

class TtsSegment {
  TtsSegment({
    required this.unit,
    this.fetchVersion = 0,
  });

  final TtsSentenceUnit unit;
  Uint8List? audio;
  bool isSilent = false;
  int fetchVersion; // Version to track if audio was fetched with current settings

  bool get isReady => isSilent || (audio != null && audio!.isNotEmpty);
}

