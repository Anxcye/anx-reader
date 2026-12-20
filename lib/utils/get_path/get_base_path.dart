import 'dart:io';
import 'dart:math';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

String documentPath = '';

/// 本次运行解析出的数据根目录。
///
/// 启动阶段 initBasePath / AnxLog.init / DBHelper.initDB 会并发解析路径，
/// 每次解析都会去探测自定义目录。探针文件名原先固定为 .anx_permission_test，
/// 并发时互相踩踏：一方刚删掉探针，另一方 delete 就抛异常，异常被当成
/// “权限已丢失”，进而把用户设置的自定义路径清空。缓存解析结果既修掉这个
/// 竞态，也避免每次取路径都去戳一次磁盘。
String? _cachedDocumentsPath;

final Random _probeRandom = Random();

/// 清除缓存，让下一次解析重新读取设置（切换存储位置后调用）
void invalidateDocumentsPathCache() {
  _cachedDocumentsPath = null;
}

/// 探测目录是否可写。
///
/// 探针文件名每次唯一，避免并发探测互相干扰；探针删除失败不影响判定结论。
Future<bool> _isPathAccessible(String path) async {
  try {
    final dir = Directory(path);
    if (!dir.existsSync()) return false;

    final probeName = '.anx_permission_test_${pid}_'
        '${DateTime.now().microsecondsSinceEpoch}_'
        '${_probeRandom.nextInt(1 << 32)}';
    final probe = File('$path${Platform.pathSeparator}$probeName');
    await probe.writeAsString('test', flush: true);
    try {
      await probe.delete();
    } catch (_) {
      // 删不掉只是留个临时文件，不代表目录不可写
    }
    return true;
  } catch (e) {
    AnxLog.warning('Path not accessible: $path, error: $e');
    return false;
  }
}

/// 获取数据根目录。
///
/// [refresh] 为 true 时忽略缓存重新解析。
Future<String> getAnxDocumentsPath({bool refresh = false}) async {
  if (!refresh && _cachedDocumentsPath != null) {
    return _cachedDocumentsPath!;
  }
  final resolved =
      await activeBackupLibraryPath(await getAnxStorageContainerPath());
  _cachedDocumentsPath = resolved;
  return resolved;
}

Future<String> getAnxStorageContainerPath() async {
  // Windows only: Check for custom storage path first
  if (AnxPlatform.isWindows) {
    final customPath = Prefs().customStoragePath;
    if (customPath != null && customPath.isNotEmpty) {
      if (!Directory(customPath).existsSync()) {
        // A removable drive can come back. Preserve its configured library.
        AnxLog.warning('Custom storage path not available: $customPath');
      } else if (await _isPathAccessible(customPath)) {
        return customPath;
      } else {
        // 目录还在但此刻写不进去（杀毒软件、索引、临时占用）。
        // 保留用户的设置，本次运行退回默认目录，下次启动再试。
        AnxLog.warning('Custom storage path temporarily inaccessible, '
            'keeping it configured: $customPath');
      }
    }
  }

  final directory = await getApplicationDocumentsDirectory();
  switch (AnxPlatform.type) {
    case AnxPlatformEnum.android:
    case AnxPlatformEnum.ohos:
      return directory.path;
    case AnxPlatformEnum.windows:
    case AnxPlatformEnum.linux:
    case AnxPlatformEnum.macos:
    case AnxPlatformEnum.ios:
      return (await getApplicationSupportDirectory()).path;
  }
}

Future<Directory> getAnxDocumentDir({bool refresh = false}) async {
  return Directory(await getAnxDocumentsPath(refresh: refresh));
}

/// 初始化数据根目录并建好各子目录。
///
/// 必须 await：documentPath 是全局值，AnxLog.init / DBHelper.initDB 都依赖
/// 它已经就绪，之前不 await 会让它们读到空字符串。
Future<void> initBasePath({bool refresh = false}) async {
  final appDocDir = await getAnxDocumentDir(refresh: refresh);
  documentPath = appDocDir.path;
  debugPrint('documentPath: $documentPath');
  for (final dir in [
    getFileDir(),
    getCoverDir(),
    getFontDir(),
    getBgimgDir()
  ]) {
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
  }
}

String getBasePath(String path) {
  // the path that in database using "/"
  path.replaceAll("/", Platform.pathSeparator);
  return '$documentPath${Platform.pathSeparator}$path';
}

Directory getFontDir({String? path}) {
  path ??= documentPath;
  return Directory('$path${Platform.pathSeparator}font');
}

Directory getCoverDir({String? path}) {
  path ??= documentPath;
  return Directory('$path${Platform.pathSeparator}cover');
}

Directory getFileDir({String? path}) {
  path ??= documentPath;
  return Directory('$path${Platform.pathSeparator}file');
}

Directory getBgimgDir({String? path}) {
  path ??= documentPath;
  return Directory('$path${Platform.pathSeparator}bgimg');
}
