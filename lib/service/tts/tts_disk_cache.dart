import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class TtsCacheStats {
  const TtsCacheStats({required this.entryCount, required this.totalBytes});

  final int entryCount;
  final int totalBytes;

  String get formattedSize {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Persistent LRU disk cache for synthesized TTS audio chunks.
/// Prevents re-fetching/re-billing when rewinding, pausing/resuming, or
/// re-listening to recent chapters.
class TtsDiskCache {
  TtsDiskCache({
    Directory? cacheDirectory,
    this.maxBytes = 200 * 1024 * 1024, // 200 MB default
  }) : _explicitDir = cacheDirectory;

  static final TtsDiskCache instance = TtsDiskCache();

  final Directory? _explicitDir;
  final int maxBytes;
  Directory? _resolvedDir;

  Future<Directory> _ensureDir() async {
    if (_resolvedDir != null) return _resolvedDir!;
    final base = _explicitDir ??
        Directory(p.join((await getTemporaryDirectory()).path, 'tts_cache'));
    if (!await base.exists()) {
      await base.create(recursive: true);
    }
    _resolvedDir = base;
    return base;
  }

  /// Builds a deterministic SHA-256 cache key isolating engine, voice,
  /// acoustic parameters, and normalized text.
  static String buildKey({
    required String engineId,
    required String voiceId,
    required double rate,
    required double pitch,
    required String text,
  }) {
    final rateKey = (rate * 100).round();
    final pitchKey = (pitch * 100).round();
    final payload = '$engineId|$voiceId|$rateKey|$pitchKey|$text';
    return sha256.convert(utf8.encode(payload)).toString();
  }

  Future<TtsAudioChunk?> get(String key) async {
    try {
      final dir = await _ensureDir();
      final audioFile = File(p.join(dir.path, '$key.audio'));
      final metaFile = File(p.join(dir.path, '$key.meta.json'));
      if (!await audioFile.exists()) return null;

      final bytes = await audioFile.readAsBytes();
      if (bytes.isEmpty) return null;

      String mimeType = TtsAudioChunk.detectMimeType(bytes);
      Duration? duration;
      var boundaries = const <TtsWordBoundary>[];

      if (await metaFile.exists()) {
        try {
          final meta =
              jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
          mimeType = meta['mimeType']?.toString() ?? mimeType;
          final durationMs = (meta['durationMs'] as num?)?.toInt();
          if (durationMs != null && durationMs >= 0) {
            duration = Duration(milliseconds: durationMs);
          }
          final rawBounds = meta['wordBoundaries'];
          if (rawBounds is List) {
            boundaries = rawBounds
                .whereType<Map>()
                .map((m) =>
                    TtsWordBoundary.fromJson(Map<String, dynamic>.from(m)))
                .toList();
          }
          // Touch lastAccessedMs for LRU accounting
          meta['lastAccessedMs'] = DateTime.now().millisecondsSinceEpoch;
          await metaFile.writeAsString(jsonEncode(meta));
        } catch (_) {}
      }

      return TtsAudioChunk(
        bytes: bytes,
        mimeType: mimeType,
        duration: duration,
        wordBoundaries: boundaries,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> put(String key, TtsAudioChunk chunk) async {
    if (chunk.isEmpty) return;
    try {
      final dir = await _ensureDir();
      final audioFile = File(p.join(dir.path, '$key.audio'));
      final metaFile = File(p.join(dir.path, '$key.meta.json'));

      await audioFile.writeAsBytes(chunk.bytes, flush: false);
      final meta = <String, dynamic>{
        'mimeType': chunk.mimeType,
        if (chunk.duration != null) 'durationMs': chunk.duration!.inMilliseconds,
        if (chunk.wordBoundaries.isNotEmpty)
          'wordBoundaries':
              chunk.wordBoundaries.map((b) => b.toJson()).toList(),
        'lastAccessedMs': DateTime.now().millisecondsSinceEpoch,
        'sizeBytes': chunk.bytes.length,
      };
      await metaFile.writeAsString(jsonEncode(meta));

      await _evictIfNeeded(dir);
    } catch (_) {
      // Cache failure must never block playback.
    }
  }

  Future<void> _evictIfNeeded(Directory dir) async {
    final entries = <({File audio, File meta, int size, int lastAccess})>[];
    var totalSize = 0;

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.audio')) continue;
      final stat = await entity.stat();
      final key = p.basenameWithoutExtension(entity.path);
      final metaFile = File(p.join(dir.path, '$key.meta.json'));
      var lastAccess = stat.modified.millisecondsSinceEpoch;
      if (await metaFile.exists()) {
        try {
          final meta = jsonDecode(await metaFile.readAsString());
          if (meta is Map && meta['lastAccessedMs'] is num) {
            lastAccess = (meta['lastAccessedMs'] as num).toInt();
          }
        } catch (_) {}
      }
      totalSize += stat.size;
      entries.add((
        audio: entity,
        meta: metaFile,
        size: stat.size,
        lastAccess: lastAccess,
      ));
    }

    if (totalSize <= maxBytes) return;

    entries.sort((a, b) => a.lastAccess.compareTo(b.lastAccess));
    for (final entry in entries) {
      if (totalSize <= maxBytes) break;
      try {
        if (await entry.audio.exists()) await entry.audio.delete();
        if (await entry.meta.exists()) await entry.meta.delete();
        totalSize -= entry.size;
      } catch (_) {}
    }
  }

  Future<TtsCacheStats> getStats() async {
    try {
      final dir = await _ensureDir();
      var count = 0;
      var bytes = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.audio')) {
          count++;
          bytes += (await entity.stat()).size;
        }
      }
      return TtsCacheStats(entryCount: count, totalBytes: bytes);
    } catch (_) {
      return const TtsCacheStats(entryCount: 0, totalBytes: 0);
    }
  }

  Future<void> clear() async {
    try {
      final dir = await _ensureDir();
      await for (final entity in dir.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }
}
