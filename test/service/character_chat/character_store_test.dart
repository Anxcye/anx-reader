import 'dart:io';

import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/service/character_chat/character_store.dart';
import 'package:anx_reader/service/character_chat/story.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  late CharacterStore store;
  late String path;
  final book = Book.mock();
  const point = (section: 1, offset: 25);
  const role = CharacterView(
      person: 'A',
      name: 'Lee',
      moment: 'At the pier',
      period: 1,
      state: 'Waiting for a boat');
  final index = StoryIndex({}, [
    const StoryScene((section: 1, offset: 2), 'A boat', 'Lee', [role]),
  ]);
  const turn = Encounter(point, role, 'Wait for me', 'I will');

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    directory = await Directory.systemTemp.createTemp('anx-character-chat-');
    path = '${directory.path}/chat.db';
    store = await CharacterStore.open(book, path: path);
  });

  tearDown(() async {
    await store.close();
    databaseFactory = null;
    await directory.delete(recursive: true);
  });

  test(
      'publication is atomic and checkpoints belong to a specific work and run',
      () async {
    await store.checkpoint('modelA', 0, {'setting': 'quay'});
    expect(await store.loadIndex(), isNull);
    expect(await store.resume('modelB'), isEmpty);
    expect((await store.resume('modelA'))['0']['setting'], 'quay');
    await store.publish(index);
    expect(await store.resume('modelA'), isEmpty);
    await expectLater(store.publish(index), throwsA(isA<DatabaseException>()));
    expect(await store.sessions(), hasLength(1));
    expect((await store.loadIndex())!.at(point)!.views.single.name, 'Lee');
  });

  test('reopen, switch, delete and late replies preserve private histories',
      () async {
    await store.publish(index);
    final first = (await store.sessions()).single;
    await store.append(first, turn);
    final second = await store.activate();
    await expectLater(store.append(first, turn), throwsStateError);
    expect((await store.read(second, index)).turns, isEmpty);
    await store.close();
    store = await CharacterStore.open(book, path: path);
    expect((await store.sessions()).first, second);
    await store.activate(first);
    final reloaded = await store.read(first, (await store.loadIndex())!);
    expect(reloaded.turns.single.answer, 'I will');
    expect(reloaded.turns.single.point, point);
    await store.deleteSession(first);
    expect((await store.sessions()).single, second);
    expect((await store.read(first, index)).turns, isEmpty);
    await store.deleteSession(second);
    expect((await store.sessions()).single, isNot(second));
  });

  test('clearing a work removes its conversations and incomplete analysis',
      () async {
    await store.publish(index);
    final id = (await store.sessions()).single;
    await store.append(id, turn);
    await store.checkpoint('different-model', 0, {'setting': 'Station'});
    expect(await store.hasProgress(), isTrue);
    await store.clear();
    expect(await store.loadIndex(), isNull);
    expect(await store.hasProgress(), isFalse);
    expect(await store.sessions(), isEmpty);
    expect((await store.read(id, index)).turns, isEmpty);
    await store.publish(index);
    expect((await store.sessions()).single, isNot(id));
  });

  test('a different book cannot load, activate or remove another session',
      () async {
    await store.publish(index);
    final first = (await store.sessions()).single;
    await store.append(first, turn);
    final other = await CharacterStore.open(book.copyWith(id: 2), path: path);
    try {
      expect(await other.loadIndex(), isNull);
      await other.publish(index);
      expect((await other.read(first, index)).turns, isEmpty);
      await expectLater(other.activate(first), throwsStateError);
      await other.deleteSession(first);
      await other.clear();
      expect((await store.read(first, index)).turns.single.question,
          'Wait for me');
    } finally {
      await other.close();
    }
  });
}
