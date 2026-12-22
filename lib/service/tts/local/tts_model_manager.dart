import 'dart:io';
import 'dart:isolate';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/local/tts_model_registry.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum LocalModelStatus {
  notInstalled,
  downloading,
  extracting,
  installed,
  error,
}

class LocalModelDownloadState {
  const LocalModelDownloadState({
    required this.modelId,
    this.status = LocalModelStatus.notInstalled,
    this.progress = 0.0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.diskBytes = 0,
    this.errorMessage,
  });

  final String modelId;
  final LocalModelStatus status;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final int diskBytes;
  final String? errorMessage;

  bool get isInstalled => status == LocalModelStatus.installed;
  bool get isBusy =>
      status == LocalModelStatus.downloading ||
      status == LocalModelStatus.extracting;

  String get formattedDiskSize {
    if (diskBytes <= 0) return '';
    if (diskBytes < 1024 * 1024) {
      return '${(diskBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(diskBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get progressBadgeText {
    if (status == LocalModelStatus.extracting) return '解压中…';
    if (totalBytes > 0) return '${(progress * 100).round()}% 取消';
    if (receivedBytes > 0) {
      return '${(receivedBytes / (1024 * 1024)).toStringAsFixed(1)} MB 取消';
    }
    return '连接中… 取消';
  }

  LocalModelDownloadState copyWith({
    LocalModelStatus? status,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    int? diskBytes,
    String? errorMessage,
    bool clearError = false,
  }) =>
      LocalModelDownloadState(
        modelId: modelId,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        receivedBytes: receivedBytes ?? this.receivedBytes,
        totalBytes: totalBytes ?? this.totalBytes,
        diskBytes: diskBytes ?? this.diskBytes,
        errorMessage:
            clearError ? null : (errorMessage ?? this.errorMessage),
      );
}

/// Resolved file layout inside an extracted `sherpa-onnx` TTS model directory.
class ResolvedLocalModelFiles {
  const ResolvedLocalModelFiles({
    required this.family,
    required this.rootDir,
    required this.primaryModelPath,
    required this.tokensPath,
    this.voicesPath = '',
    this.vocoderPath = '',
    this.lexiconPaths = '',
    this.ruleFsts = '',
  });

  final LocalTtsModelFamily family;
  final String rootDir;
  final String primaryModelPath;
  final String tokensPath;
  final String voicesPath;
  final String vocoderPath;
  final String lexiconPaths;
  final String ruleFsts;

  Map<String, dynamic> toMap() => {
        'family': family.name,
        'rootDir': rootDir,
        'primaryModelPath': primaryModelPath,
        'tokensPath': tokensPath,
        'voicesPath': voicesPath,
        'vocoderPath': vocoderPath,
        'lexiconPaths': lexiconPaths,
        'ruleFsts': ruleFsts,
      };
}

/// Manages on-demand downloading, background extraction, discovery, and cleanup
/// of on-device `sherpa-onnx` neural TTS model packs.
class TtsModelManager {
  TtsModelManager({Directory? baseDirectory}) : _explicitBaseDir = baseDirectory;

  static final TtsModelManager instance = TtsModelManager();

  final Directory? _explicitBaseDir;
  Directory? _modelsBaseDir;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 25),
      receiveTimeout: const Duration(minutes: 15),
      headers: const {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36',
      },
    ),
  );
  final Map<String, CancelToken> _activeCancels = {};
  final Set<String> _installedCache = {};

  final ValueNotifier<Map<String, LocalModelDownloadState>> statesNotifier =
      ValueNotifier<Map<String, LocalModelDownloadState>>({
    for (final spec in LocalTtsModelRegistry.models)
      spec.id: LocalModelDownloadState(modelId: spec.id),
  });

  Future<Directory> _ensureBaseDir() async {
    if (_modelsBaseDir != null) return _modelsBaseDir!;
    final root = _explicitBaseDir ??
        Directory(
          p.join((await getApplicationSupportDirectory()).path, 'tts_models'),
        );
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    _modelsBaseDir = root;
    return root;
  }

  bool isInstalledSync(String modelId) => _installedCache.contains(modelId);

  Future<void> refreshStates() async {
    final base = await _ensureBaseDir();
    final updated = Map<String, LocalModelDownloadState>.from(
      statesNotifier.value,
    );

    for (final spec in LocalTtsModelRegistry.models) {
      final current = updated[spec.id] ?? LocalModelDownloadState(modelId: spec.id);
      if (current.isBusy || current.status == LocalModelStatus.error) continue;

      final modelDir = Directory(p.join(base.path, spec.id));
      final resolved = await _resolveModelFilesInDir(spec.family, modelDir);
      if (resolved != null) {
        _installedCache.add(spec.id);
        final diskBytes = await _computeDirectorySize(modelDir);
        updated[spec.id] = LocalModelDownloadState(
          modelId: spec.id,
          status: LocalModelStatus.installed,
          progress: 1.0,
          diskBytes: diskBytes,
        );
      } else {
        _installedCache.remove(spec.id);
        updated[spec.id] = LocalModelDownloadState(
          modelId: spec.id,
          status: LocalModelStatus.notInstalled,
        );
      }
    }
    statesNotifier.value = updated;
  }

  Future<ResolvedLocalModelFiles?> resolveInstalledModel(String modelId) async {
    final base = await _ensureBaseDir();
    final spec = LocalTtsModelRegistry.byId(modelId);
    final dir = Directory(p.join(base.path, spec.id));
    final resolved = await _resolveModelFilesInDir(spec.family, dir);
    if (resolved != null) {
      _installedCache.add(spec.id);
    } else {
      _installedCache.remove(spec.id);
    }
    return resolved;
  }

  void _updateState(String modelId, LocalModelDownloadState state) {
    final next = Map<String, LocalModelDownloadState>.from(statesNotifier.value);
    next[modelId] = state;
    statesNotifier.value = next;
  }

  Future<void> downloadModel(
    String modelId, {
    String? customUrl,
  }) async {
    final spec = LocalTtsModelRegistry.byId(modelId);
    final current = statesNotifier.value[modelId];
    if (current != null && current.isBusy) return;

    final base = await _ensureBaseDir();
    final archiveFile = File(p.join(base.path, '$modelId.tar.bz2.part'));
    final targetDir = Directory(p.join(base.path, modelId));

    final cancelToken = CancelToken();
    _activeCancels[modelId] = cancelToken;

    final mirror = Prefs().ttsLocalModelMirror;
    final url = (customUrl != null && customUrl.trim().isNotEmpty)
        ? customUrl.trim()
        : spec.downloadUrlForMirror(mirror);

    _updateState(
      modelId,
      LocalModelDownloadState(
        modelId: modelId,
        status: LocalModelStatus.downloading,
        progress: 0.0,
      ),
    );

    try {
      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }

      await _dio.download(
        url,
        archiveFile.path,
        cancelToken: cancelToken,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          _updateState(
            modelId,
            LocalModelDownloadState(
              modelId: modelId,
              status: LocalModelStatus.downloading,
              progress: progress,
              receivedBytes: received,
              totalBytes: total,
            ),
          );
        },
      );

      _updateState(
        modelId,
        LocalModelDownloadState(
          modelId: modelId,
          status: LocalModelStatus.extracting,
          progress: 1.0,
        ),
      );

      if (await targetDir.exists()) {
        await targetDir.delete(recursive: true);
      }
      await targetDir.create(recursive: true);

      final archivePath = archiveFile.path;
      final destPath = targetDir.path;
      await extractTarBz2InIsolate(archivePath, destPath);

      if (await archiveFile.exists()) {
        await archiveFile.delete();
      }

      // Download any companion files (e.g. Matcha's vocos vocoder ONNX)
      for (final extra in spec.extraFiles) {
        final extraPath = p.join(targetDir.path, extra.fileName);
        final extraUrl = extra.downloadUrlForMirror(mirror);
        _updateState(
          modelId,
          LocalModelDownloadState(
            modelId: modelId,
            status: LocalModelStatus.downloading,
            progress: 0.0,
          ),
        );
        await _dio.download(
          extraUrl,
          extraPath,
          cancelToken: cancelToken,
          deleteOnError: true,
          onReceiveProgress: (received, total) {
            final progress =
                total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
            _updateState(
              modelId,
              LocalModelDownloadState(
                modelId: modelId,
                status: LocalModelStatus.downloading,
                progress: progress,
                receivedBytes: received,
                totalBytes: total,
              ),
            );
          },
        );
      }

      final resolved = await _resolveModelFilesInDir(spec.family, targetDir);
      if (resolved == null) {
        throw Exception('解压完成但未找到有效的 ONNX 模型文件');
      }

      _installedCache.add(modelId);
      final diskBytes = await _computeDirectorySize(targetDir);
      _updateState(
        modelId,
        LocalModelDownloadState(
          modelId: modelId,
          status: LocalModelStatus.installed,
          progress: 1.0,
          diskBytes: diskBytes,
        ),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        _updateState(
          modelId,
          LocalModelDownloadState(
            modelId: modelId,
            status: LocalModelStatus.notInstalled,
          ),
        );
      } else {
        AnxLog.severe('Local TTS model download error: $e');
        final statusCode = e.response?.statusCode;
        final reason = statusCode != null
            ? 'HTTP $statusCode'
            : (e.type == DioExceptionType.connectionTimeout ||
                    e.type == DioExceptionType.receiveTimeout
                ? '连接超时'
                : '网络异常');
        _updateState(
          modelId,
          LocalModelDownloadState(
            modelId: modelId,
            status: LocalModelStatus.error,
            errorMessage: '下载失败（$reason），请切换上方下载源后重试',
          ),
        );
      }
    } catch (e) {
      AnxLog.severe('Local TTS model install error: $e');
      _updateState(
        modelId,
        LocalModelDownloadState(
          modelId: modelId,
          status: LocalModelStatus.error,
          errorMessage: e.toString().replaceFirst('Exception: ', ''),
        ),
      );
    } finally {
      _activeCancels.remove(modelId);
      if (await archiveFile.exists()) {
        try {
          await archiveFile.delete();
        } catch (_) {}
      }
    }
  }

  void cancelDownload(String modelId) {
    _activeCancels[modelId]?.cancel('user_cancelled');
  }

  Future<void> deleteModel(String modelId) async {
    cancelDownload(modelId);
    final base = await _ensureBaseDir();
    final targetDir = Directory(p.join(base.path, modelId));
    if (await targetDir.exists()) {
      await targetDir.delete(recursive: true);
    }
    _installedCache.remove(modelId);
    _updateState(
      modelId,
      LocalModelDownloadState(
        modelId: modelId,
        status: LocalModelStatus.notInstalled,
      ),
    );
  }

  /// Runs `.tar.bz2` extraction in a fresh isolate without capturing any
  /// instance state (`this`, `CancelToken`, `Dio`, etc.).
  static Future<void> extractTarBz2InIsolate(
    String archivePath,
    String destDir,
  ) {
    return Isolate.run(() => _extractTarBz2Sync(archivePath, destDir));
  }

  static void _extractTarBz2Sync(String archivePath, String destDir) {
    final tarPath = '$archivePath.tar';
    final input = InputFileStream(archivePath);
    final tarOut = OutputFileStream(tarPath);
    try {
      // Stream-decompress .tar.bz2 -> .tar directly on disk to keep peak RAM low
      BZip2Decoder().decodeStream(input, tarOut);
    } finally {
      input.closeSync();
      tarOut.closeSync();
    }

    final tarIn = InputFileStream(tarPath);
    try {
      final archive = TarDecoder().decodeBuffer(tarIn);
      for (final file in archive) {
        final outPath = p.normalize(p.join(destDir, file.name));
        if (!p.isWithin(destDir, outPath)) continue; // guard zip-slip
        if (file.isFile) {
          final outFile = File(outPath);
          outFile.parent.createSync(recursive: true);
          final outStream = OutputFileStream(outPath);
          try {
            file.writeContent(outStream);
          } finally {
            outStream.closeSync();
          }
          file.clear();
        } else {
          Directory(outPath).createSync(recursive: true);
        }
      }
    } finally {
      tarIn.closeSync();
      try {
        final f = File(tarPath);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  static Future<ResolvedLocalModelFiles?> _resolveModelFilesInDir(
    LocalTtsModelFamily family,
    Directory dir,
  ) async {
    if (!await dir.exists()) return null;

    final allFiles = <File>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) allFiles.add(entity);
    }
    if (allFiles.isEmpty) return null;

    File? findByPredicate(bool Function(String baseName) test) {
      for (final f in allFiles) {
        if (test(p.basename(f.path).toLowerCase())) return f;
      }
      return null;
    }

    final tokensFile = findByPredicate((n) => n == 'tokens.txt');
    if (tokensFile == null) return null;

    final lexicons = allFiles
        .where((f) {
          final name = p.basename(f.path).toLowerCase();
          return name.startsWith('lexicon') && name.endsWith('.txt');
        })
        .map((f) => f.path)
        .toList()
      ..sort();

    final fsts = allFiles
        .where((f) => p.basename(f.path).toLowerCase().endsWith('.fst'))
        .map((f) => f.path)
        .toList()
      ..sort();

    if (family == LocalTtsModelFamily.kokoro) {
      final modelFile = findByPredicate(
            (n) => n == 'model.int8.onnx' || n == 'model.onnx',
          ) ??
          findByPredicate((n) => n.endsWith('.onnx'));
      final voicesFile = findByPredicate((n) => n == 'voices.bin');
      if (modelFile == null || voicesFile == null) return null;

      return ResolvedLocalModelFiles(
        family: family,
        rootDir: modelFile.parent.path,
        primaryModelPath: modelFile.path,
        tokensPath: tokensFile.path,
        voicesPath: voicesFile.path,
        lexiconPaths: lexicons.join(','),
        ruleFsts: fsts.join(','),
      );
    } else {
      // Matcha-TTS requires an acoustic model + vocoder (e.g. vocos-*.onnx)
      final vocoderFile = findByPredicate(
        (n) => n.endsWith('.onnx') && (n.contains('vocos') || n.contains('hifigan')),
      );
      final acousticFile = findByPredicate(
        (n) =>
            n.endsWith('.onnx') &&
            (vocoderFile == null || fNameDiff(n, p.basename(vocoderFile.path).toLowerCase())),
      );
      if (acousticFile == null || vocoderFile == null) return null;

      return ResolvedLocalModelFiles(
        family: family,
        rootDir: acousticFile.parent.path,
        primaryModelPath: acousticFile.path,
        tokensPath: tokensFile.path,
        vocoderPath: vocoderFile.path,
        lexiconPaths: lexicons.join(','),
        ruleFsts: fsts.join(','),
      );
    }
  }

  static bool fNameDiff(String a, String b) => a != b;

  static Future<int> _computeDirectorySize(Directory dir) async {
    var total = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          total += (await entity.stat()).size;
        }
      }
    } catch (_) {}
    return total;
  }
}
