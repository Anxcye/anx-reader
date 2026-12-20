import 'dart:async';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/sync/webdav_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final executable = Platform.environment['ANX_TEST_RCLONE'];
  test(
    'rclone: first publish and locked replace round trip real SQLite',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'anx-rclone-snapshot-',
      );
      addTearDown(() => temp.delete(recursive: true));
      final serverDir = await Directory(p.join(temp.path, 'remote')).create();
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();

      final process = await Process.start(executable!, [
        'serve',
        'webdav',
        serverDir.path,
        '--addr',
        '127.0.0.1:$port',
      ]);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      addTearDown(() async {
        process.kill();
        await process.exitCode.timeout(const Duration(seconds: 5));
      });
      final base = 'http://127.0.0.1:$port';
      final probe = HttpClient();
      addTearDown(probe.close);
      var ready = false;
      for (var i = 0; i < 30; i++) {
        try {
          final result = await (await probe.getUrl(Uri.parse(base))).close();
          await result.drain<void>();
          ready = true;
          break;
        } on SocketException {
          await Future<void>.delayed(const Duration(milliseconds: 75));
        }
      }
      expect(ready, isTrue);

      SharedPreferences.setMockInitialValues({});
      await Prefs().initPrefs();
      sqfliteFfiInit();
      final client = WebdavClient(url: base, username: '', password: '');
      final other = WebdavClient(url: base, username: '', password: '');
      const path = 'anx/database7.db';
      await client.mkdirAll('anx');

      Future<String> snapshot(String fileName, String note) async {
        final db = await databaseFactoryFfi.openDatabase(
          p.join(temp.path, fileName),
        );
        try {
          await db.execute('CREATE TABLE notes(body TEXT)');
          await db.insert('notes', {'body': note});
          return db.path;
        } finally {
          await db.close();
        }
      }

      final first = await snapshot('old.db', 'old fixture');
      await client.uploadDatabase(first, path, expected: null);
      final expected = await client.readProps(path);
      expect(expected!.eTag, startsWith('"'));
      final expectedByOther = await other.readProps(path);
      final second = await snapshot('new.db', 'new fixture');
      await client.uploadDatabase(second, path, expected: expected);
      final third = await snapshot('third.db', 'stale second client');
      await expectLater(
        other.uploadDatabase(third, path, expected: expectedByOther),
        throwsStateError,
      );

      final roundTrip = p.join(temp.path, 'roundtrip.db');
      await client.downloadFile(path, roundTrip);
      final db = await databaseFactoryFfi.openDatabase(
        roundTrip,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        expect(
          (await db.rawQuery('PRAGMA quick_check')).single.values.single,
          'ok',
        );
        expect((await db.query('notes')).single['body'], 'new fixture');
      } finally {
        await db.close();
      }
      expect((await client.readDir('anx')).map((item) => item.name), [
        'database7.db',
      ]);
      final ordinary = await File(p.join(temp.path, 'ordinary.txt'))
          .writeAsString('small book asset fixture');
      await other.mkdirAll('anx/data');
      await other.uploadFile(ordinary.path, 'anx/data/ordinary.txt',
          replace: false);
      final retrieved = File(p.join(temp.path, 'ordinary-roundtrip.txt'));
      await client.downloadFile('anx/data/ordinary.txt', retrieved.path);
      expect(await retrieved.readAsString(), 'small book asset fixture');
    },
    skip: executable == null
        ? 'Set ANX_TEST_RCLONE to exercise a local server'
        : false,
  );
}
