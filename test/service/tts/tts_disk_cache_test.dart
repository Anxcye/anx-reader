import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/tts_disk_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('anx_tts_cache_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('stores and restores audio chunk with mime, duration, and word boundaries',
      () async {
    final cache = TtsDiskCache(cacheDirectory: tempDir, maxBytes: 1024 * 1024);
    final key = TtsDiskCache.buildKey(
      engineId: 'localNeural',
      voiceId: '45',
      rate: 1.0,
      pitch: 1.0,
      text: '你好世界',
    );
    final chunk = TtsAudioChunk(
      bytes: Uint8List.fromList([0x52, 0x49, 0x46, 0x46, 1, 2, 3, 4]),
      mimeType: 'audio/wav',
      duration: const Duration(milliseconds: 1450),
      wordBoundaries: const [
        TtsWordBoundary(charStart: 0, charEnd: 2, offsetMs: 0, durationMs: 600),
        TtsWordBoundary(
            charStart: 2, charEnd: 4, offsetMs: 600, durationMs: 850),
      ],
    );

    await cache.put(key, chunk);
    final restored = await cache.get(key);

    expect(restored, isNotNull);
    expect(restored!.bytes, chunk.bytes);
    expect(restored.mimeType, 'audio/wav');
    expect(restored.duration, const Duration(milliseconds: 1450));
    expect(restored.wordBoundaries.length, 2);
    expect(restored.wordBoundaries.last.charEnd, 4);
  });

  test('evicts oldest entries when cache exceeds maxBytes', () async {
    final cache = TtsDiskCache(cacheDirectory: tempDir, maxBytes: 12);

    final k1 = TtsDiskCache.buildKey(
        engineId: 'e', voiceId: 'v', rate: 1, pitch: 1, text: 'one');
    final k2 = TtsDiskCache.buildKey(
        engineId: 'e', voiceId: 'v', rate: 1, pitch: 1, text: 'two');
    final k3 = TtsDiskCache.buildKey(
        engineId: 'e', voiceId: 'v', rate: 1, pitch: 1, text: 'three');

    await cache.put(k1, TtsAudioChunk(bytes: Uint8List(8)));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await cache.put(k2, TtsAudioChunk(bytes: Uint8List(8)));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await cache.put(k3, TtsAudioChunk(bytes: Uint8List(8)));

    expect(await cache.get(k1), isNull);
    expect(await cache.get(k3), isNotNull);

    final stats = await cache.getStats();
    expect(stats.totalBytes, lessThanOrEqualTo(12));
  });
}
