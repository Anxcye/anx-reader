import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Callback for migration progress updates
typedef MigrationProgressCallback = void Function(
    String currentItem, int progress, int total);

/// 需要迁移的目录，与 get_base_path 中的目录定义保持一致
const List<String> _dataFolders = ['file', 'cover', 'font', 'bgimg', 'databases'];
const String _logFileName = 'anx_reader.log';
const String _dbFileName = 'app_database.db';
const String _databasesFolder = 'databases';

/// 把源目录的数据复制到目标目录，**不删除任何源数据**。
///
/// 原实现复制完立刻 `delete(recursive: true)` 源目录，而 Windows 上
/// `databases/app_database.db` 正被当前进程的 SQLite 连接独占，删除必然抛
/// `PathAccessException (errno = 32)`；整个迁移于是被判失败，用户设置的自定义
/// 路径也不会写入。由于 dataFolders 把 databases 排在最后，失败发生时前四个
/// 源目录已经被删掉，留下“文件已迁走、路径没换、源目录还在”的半残状态。
///
/// 现在这里只负责复制并把结果报告给调用方；切换路径与清理旧目录交给
/// [completePendingStorageMigration]，在下次启动、数据库尚未打开时执行。
Future<bool> performStorageMigration({
  required String sourcePath,
  required String destinationPath,
  MigrationProgressCallback? onProgress,
}) async {
  const int totalItems = 6; // 5 个目录 + 日志文件
  final touched = <String>[];

  if (_samePath(sourcePath, destinationPath)) {
    AnxLog.severe('StorageMigration: source and destination are identical');
    return false;
  }

  try {
    for (int i = 0; i < _dataFolders.length; i++) {
      final folder = _dataFolders[i];
      onProgress?.call(folder, i + 1, totalItems);

      final sourceDir =
          Directory('$sourcePath${Platform.pathSeparator}$folder');
      final destDir =
          Directory('$destinationPath${Platform.pathSeparator}$folder');

      if (!sourceDir.existsSync()) {
        continue;
      }

      if (!destDir.existsSync()) {
        await destDir.create(recursive: true);
      }
      touched.add(folder);

      if (folder == _databasesFolder) {
        await _copyDatabases(sourceDir, destDir);
      } else {
        await _copyDirectory(sourceDir, destDir);
      }

      AnxLog.info('StorageMigration: Copied $folder successfully');
    }

    onProgress?.call(_logFileName, 6, totalItems);
    final sourceLogFile =
        File('$sourcePath${Platform.pathSeparator}$_logFileName');
    if (sourceLogFile.existsSync()) {
      final destLogFile =
          File('$destinationPath${Platform.pathSeparator}$_logFileName');
      touched.add(_logFileName);
      await _copyFileWithRetry(sourceLogFile, destLogFile);
      AnxLog.info('StorageMigration: Copied log file successfully');
    }

    AnxLog.info('StorageMigration: All data copied, '
        'switch takes effect on next start');
    return true;
  } catch (e) {
    AnxLog.severe('StorageMigration failed while copying: $e');
    // 回滚：把本次写到目标目录的内容清掉，让用户可以直接重试
    for (final name in touched) {
      final path = '$destinationPath${Platform.pathSeparator}$name';
      try {
        final type = FileSystemEntity.typeSync(path);
        if (type == FileSystemEntityType.directory) {
          await Directory(path).delete(recursive: true);
        } else if (type == FileSystemEntityType.file) {
          await File(path).delete();
        }
      } catch (rollbackError) {
        AnxLog.warning(
            'StorageMigration rollback failed for $path: $rollbackError');
      }
    }
    return false;
  }
}

/// 启动时收尾上一次迁移：切换自定义路径并删除旧目录。
///
/// 此刻数据库还没有 open、日志也还没 init，删旧数据不会再撞文件占用，
/// 这正是原实现在迁移按钮按下那一刻做不到的事情。
///
/// 注意：本函数在 AnxLog.init() 之前运行，只能用 debugPrint 输出。
Future<void> completePendingStorageMigration() async {
  final from = Prefs().pendingStorageMoveFrom;
  final to = Prefs().pendingStorageMoveTo;

  if (from == null || to == null) {
    return;
  }

  void clearPending() {
    Prefs().pendingStorageMoveFrom = null;
    Prefs().pendingStorageMoveTo = null;
  }

  if (_samePath(from, to)) {
    clearPending();
    return;
  }

  try {
    final newDbFile = File('$to${Platform.pathSeparator}$_databasesFolder'
        '${Platform.pathSeparator}$_dbFileName');
    if (!Directory(to).existsSync() || !newDbFile.existsSync()) {
      // 新位置不完整（例如用户中途把目标盘拔了），放弃这次切换，旧数据不动
      debugPrint('StorageMigration: pending target incomplete ($to), '
          'keeping previous location');
      clearPending();
      return;
    }

    Prefs().customStoragePath = to;
    invalidateDocumentsPathCache();
    debugPrint('StorageMigration: storage switched to $to');

    // 新位置已经完整，旧目录的清理是尽力而为，删不掉只留残余
    for (final folder in _dataFolders) {
      final oldDir = Directory('$from${Platform.pathSeparator}$folder');
      if (!oldDir.existsSync()) continue;
      try {
        await oldDir.delete(recursive: true);
        debugPrint('StorageMigration: removed old $folder');
      } catch (e) {
        debugPrint('StorageMigration: could not remove old $folder: $e');
      }
    }

    final oldLogFile = File('$from${Platform.pathSeparator}$_logFileName');
    if (oldLogFile.existsSync()) {
      try {
        await oldLogFile.delete();
      } catch (e) {
        debugPrint('StorageMigration: could not remove old log file: $e');
      }
    }

    clearPending();
    debugPrint('StorageMigration: Completed successfully');
  } catch (e) {
    debugPrint('StorageMigration: completing pending migration failed: $e');
    clearPending();
  }
}

/// Checks if a directory is empty (contains no files or subdirectories)
Future<bool> isDirectoryEmpty(String path) async {
  final dir = Directory(path);
  if (!dir.existsSync()) {
    return true;
  }
  final contents = await dir.list().toList();
  return contents.isEmpty;
}

/// Gets the default storage path for Windows/macOS
Future<String> getDefaultStoragePath() async {
  return (await getApplicationSupportDirectory()).path;
}

bool _samePath(String a, String b) {
  String normalize(String p) {
    var value = p.replaceAll('/', Platform.pathSeparator);
    while (value.length > 1 && value.endsWith(Platform.pathSeparator)) {
      value = value.substring(0, value.length - 1);
    }
    return value.toLowerCase();
  }

  return normalize(a) == normalize(b);
}

/// 复制 databases 目录。
///
/// 整个目录连 -wal/-shm/-journal 一起原样复制：SQLite 打开副本时能靠这些
/// 附属文件把未提交的事务回滚、或把 WAL 内容重放，落到一份一致的数据库上。
/// 只拷 .db 而丢掉 sidecar 才是真正会导致副本损坏的做法。
Future<void> _copyDatabases(Directory source, Directory destination) async {
  await for (final entity in source.list(recursive: false)) {
    final name = _basename(entity.path);

    if (entity is Directory) {
      final newDir =
          Directory('${destination.path}${Platform.pathSeparator}$name');
      await newDir.create(recursive: true);
      await _copyDatabases(entity, newDir);
    } else if (entity is File) {
      await _copyFileWithRetry(
          entity, File('${destination.path}${Platform.pathSeparator}$name'));
    }
  }
}

String _basename(String path) => path.split(Platform.pathSeparator).last;

/// 带重试的文件复制，容忍杀毒软件/索引服务的瞬时锁
Future<void> _copyFileWithRetry(File source, File destination) async {
  Object? lastError;
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      await source.copy(destination.path);
      return;
    } catch (e) {
      lastError = e;
      await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
    }
  }
  throw lastError!;
}

/// Recursively copies a directory
Future<void> _copyDirectory(Directory source, Directory destination) async {
  await for (final entity in source.list(recursive: false)) {
    final newPath =
        '${destination.path}${Platform.pathSeparator}${entity.path.split(Platform.pathSeparator).last}';

    if (entity is File) {
      await _copyFileWithRetry(entity, File(newPath));
    } else if (entity is Directory) {
      final newDir = Directory(newPath);
      await newDir.create(recursive: true);
      await _copyDirectory(entity, newDir);
    }
  }
}
