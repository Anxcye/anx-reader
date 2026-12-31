import 'dart:convert';

import 'package:anx_platform_plugins/database.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';

import 'story.dart';

/// Private to this library. The normal bookshelf database is synced by
/// WebDAV, so neither analysis nor private conversations belong there.
class CharacterStore {
  CharacterStore._(this._db, this._book);

  final Database _db;
  final String _book;

  static Future<CharacterStore> open(Book book, {String? path}) async {
    final db = await openDatabase(
      path ?? getBasePath('character_chat.db'),
      version: 1,
      singleInstance: false,
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE works (
          book TEXT PRIMARY KEY, story TEXT NOT NULL, active INTEGER NOT NULL
        )''');
        await db.execute('''CREATE TABLE checkpoints (
          book TEXT, source TEXT, step INTEGER, result TEXT NOT NULL,
          PRIMARY KEY (book, source, step)
        )''');
        await db.execute('''CREATE TABLE sessions (
          id INTEGER PRIMARY KEY AUTOINCREMENT, book TEXT NOT NULL
        )''');
        await db.execute('''CREATE TABLE exchanges (
          id INTEGER PRIMARY KEY AUTOINCREMENT, session INTEGER NOT NULL,
          payload TEXT NOT NULL
        )''');
      },
    );
    return CharacterStore._(db, '${book.id}/${book.md5 ?? book.filePath}');
  }

  Future<void> close() => _db.close();

  Future<void> clear() => _db.transaction((tx) async {
        await tx.rawDelete('''
          DELETE FROM exchanges WHERE session IN
            (SELECT id FROM sessions WHERE book = ?)
        ''', [_book]);
        for (final table in ['sessions', 'checkpoints', 'works']) {
          await tx.delete(table, where: 'book = ?', whereArgs: [_book]);
        }
      });

  Future<StoryIndex?> loadIndex() async {
    final rows = await _db.query('works',
        columns: ['story'], where: 'book = ?', whereArgs: [_book]);
    if (rows.isEmpty) return null;
    return StoryIndex.fromJson(jsonDecode(rows.single['story'] as String));
  }

  Future<Map<String, dynamic>> resume(String source) async {
    final rows = await _db.query('checkpoints',
        where: 'book = ? AND source = ?', whereArgs: [_book, source]);
    return {
      for (final row in rows)
        row['step'].toString(): jsonDecode(row['result'] as String),
    };
  }

  Future<bool> hasProgress() async => (await _db.query('checkpoints',
          columns: ['step'], where: 'book = ?', whereArgs: [_book], limit: 1))
      .isNotEmpty;

  Future<void> checkpoint(String source, int step, Object result) async {
    await _db.insert(
        'checkpoints',
        {
          'book': _book,
          'source': source,
          'step': step,
          'result': jsonEncode(result),
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// A partial or concurrent preparation must never replace a published
  /// index: saved exchanges point to its original, immutable perspectives.
  Future<void> publish(StoryIndex index) => _db.transaction((tx) async {
        final first = await tx.insert('sessions', {'book': _book});
        await tx.insert('works', {
          'book': _book,
          'story': jsonEncode(index),
          'active': first,
        });
        await tx.delete('checkpoints', where: 'book = ?', whereArgs: [_book]);
      });

  Future<List<int>> sessions() async {
    final rows = await _db.rawQuery('''
      SELECT s.id FROM sessions s JOIN works w ON w.book = s.book
      WHERE s.book = ? ORDER BY s.id = w.active DESC, s.id DESC
    ''', [_book]);
    return rows.map((row) => row['id'] as int).toList();
  }

  Future<int> activate([int? id]) => _db.transaction((tx) async {
        id ??= await tx.insert('sessions', {'book': _book});
        final updated = await tx.rawUpdate('''
          UPDATE works SET active = ? WHERE book = ?
          AND EXISTS (SELECT 1 FROM sessions WHERE id = ? AND book = ?)
        ''', [id, _book, id, _book]);
        if (updated != 1) throw StateError('Unknown character session');
        return id!;
      });

  Future<StorySession> read(int id, StoryIndex index) async {
    final rows = await _db.rawQuery('''
      SELECT e.payload FROM exchanges e JOIN sessions s ON e.session = s.id
      WHERE s.book = ? AND s.id = ? ORDER BY e.id
    ''', [_book, id]);
    return StorySession([
      for (final row in rows)
        Encounter.fromJson(jsonDecode(row['payload'] as String), index),
    ]);
  }

  Future<void> append(int id, Encounter turn) => _db.transaction((tx) async {
        final current = await tx.query('works',
            columns: ['active'],
            where: 'book = ? AND active = ?',
            whereArgs: [_book, id]);
        if (current.isEmpty) throw StateError('Character session changed');
        await tx
            .insert('exchanges', {'session': id, 'payload': jsonEncode(turn)});
      });

  Future<void> deleteSession(int id) => _db.transaction((tx) async {
        final deleted = await tx.delete('sessions',
            where: 'id = ? AND book = ?', whereArgs: [id, _book]);
        if (deleted == 0) return;
        await tx.delete('exchanges', where: 'session = ?', whereArgs: [id]);
        final remaining = await tx.query('sessions',
            columns: ['id'],
            where: 'book = ?',
            whereArgs: [_book],
            orderBy: 'id DESC',
            limit: 1);
        final next = remaining.isNotEmpty
            ? remaining.single['id']
            : await tx.insert('sessions', {'book': _book});
        await tx.update('works', {'active': next},
            where: 'book = ? AND active = ?', whereArgs: [_book, id]);
      });
}
