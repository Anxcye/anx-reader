import 'dart:io';

import 'package:anx_reader/utils/get_path/storage_migration.dart';
import 'package:flutter_test/flutter_test.dart';

/// 迁移相关的回归测试。
///
/// 背景：旧实现复制完立刻递归删除源目录。Windows 上 `databases/app_database.db`
/// 被本进程 SQLite 连接独占，删除抛 PathAccessException(errno=32)，于是整个
/// 迁移被判失败、自定义路径也不写入；而 dataFolders 把 databases 排在最后，
/// 失败时前四个源目录已经被删掉，留下半残状态。
///
/// 现在复制与清理被拆开：复制阶段绝不删除源数据，清理放在下次启动。
void main() {
  late Directory sandbox;

  setUp(() {
    sandbox = Directory.systemTemp.createTempSync('anx_storage_migration_');
  });

  tearDown(() {
    if (sandbox.existsSync()) {
      sandbox.deleteSync(recursive: true);
    }
  });

  Directory dirUnder(Directory parent, String name) =>
      Directory('${parent.path}${Platform.pathSeparator}$name');

  File fileUnder(Directory parent, String name) =>
      File('${parent.path}${Platform.pathSeparator}$name');

  /// 造一份和真实数据布局一致的数据根目录
  Directory buildSource(String name) {
    final root = dirUnder(sandbox, name)..createSync(recursive: true);
    for (final folder in ['file', 'cover', 'font', 'bgimg', 'databases']) {
      final dir = dirUnder(root, folder)..createSync(recursive: true);
      fileUnder(dir, '$folder.dat').writeAsStringSync('$folder-payload');
    }
    fileUnder(dirUnder(root, 'databases'), 'app_database.db')
        .writeAsStringSync('fake-sqlite-bytes');
    fileUnder(dirUnder(root, 'databases'), 'app_database.db-wal')
        .writeAsStringSync('fake-wal');
    fileUnder(root, 'anx_reader.log').writeAsStringSync('log-line\n');
    return root;
  }

  test('复制全部内容到新位置', () async {
    final source = buildSource('src');
    final destination = dirUnder(sandbox, 'dst')..createSync(recursive: true);

    final ok = await performStorageMigration(
      sourcePath: source.path,
      destinationPath: destination.path,
    );

    expect(ok, isTrue);

    for (final folder in ['file', 'cover', 'font', 'bgimg', 'databases']) {
      final copied = fileUnder(dirUnder(destination, folder), '$folder.dat');
      expect(copied.existsSync(), isTrue, reason: '$folder 没有复制过去');
      expect(copied.readAsStringSync(), '$folder-payload');
    }
    expect(
      fileUnder(dirUnder(destination, 'databases'), 'app_database.db')
          .readAsStringSync(),
      'fake-sqlite-bytes',
    );
    // 数据库附属文件也要跟着走，SQLite 打开副本时才能自行恢复
    expect(
      fileUnder(dirUnder(destination, 'databases'), 'app_database.db-wal')
          .existsSync(),
      isTrue,
    );
    expect(fileUnder(destination, 'anx_reader.log').readAsStringSync(),
        'log-line\n');
  });

  test('复制阶段绝不删除源数据（回归：旧实现会在这里抛 errno 32）', () async {
    final source = buildSource('src');
    final destination = dirUnder(sandbox, 'dst')..createSync(recursive: true);

    // 用独占句柄模拟"数据库连接还开着"，这正是真实运行时删除失败的原因
    final lockedDb =
        fileUnder(dirUnder(source, 'databases'), 'app_database.db')
            .openSync(mode: FileMode.append);
    try {
      final ok = await performStorageMigration(
        sourcePath: source.path,
        destinationPath: destination.path,
      );
      expect(ok, isTrue, reason: '数据库被占用时迁移仍应成功');

      // 源目录必须原样还在
      for (final folder in ['file', 'cover', 'font', 'bgimg', 'databases']) {
        expect(dirUnder(source, folder).existsSync(), isTrue,
            reason: '源 $folder 被删除了');
      }
      expect(fileUnder(source, 'anx_reader.log').existsSync(), isTrue,
          reason: '源日志被删除了');
    } finally {
      lockedDb.closeSync();
    }
  });

  test('源与目标相同直接拒绝', () async {
    final source = buildSource('src');
    final ok = await performStorageMigration(
      sourcePath: source.path,
      destinationPath: '${source.path}${Platform.pathSeparator}',
    );
    expect(ok, isFalse);
  });

  test('不存在的数据目录直接跳过', () async {
    final source = dirUnder(sandbox, 'src')..createSync(recursive: true);
    // 只造一个目录，其余应被跳过
    dirUnder(source, 'file').createSync(recursive: true);
    fileUnder(dirUnder(source, 'file'), 'a.epub').writeAsStringSync('book');
    final destination = dirUnder(sandbox, 'dst')..createSync(recursive: true);

    final ok = await performStorageMigration(
      sourcePath: source.path,
      destinationPath: destination.path,
    );

    expect(ok, isTrue);
    expect(fileUnder(dirUnder(destination, 'file'), 'a.epub').existsSync(),
        isTrue);
    expect(dirUnder(destination, 'databases').existsSync(), isFalse);
  });

  test('isDirectoryEmpty 判定', () async {
    final empty = dirUnder(sandbox, 'empty')..createSync(recursive: true);
    expect(await isDirectoryEmpty(empty.path), isTrue);

    fileUnder(empty, 'x.tmp').writeAsStringSync('x');
    expect(await isDirectoryEmpty(empty.path), isFalse);

    expect(await isDirectoryEmpty('${sandbox.path}${Platform.pathSeparator}nope'),
        isTrue);
  });
}
