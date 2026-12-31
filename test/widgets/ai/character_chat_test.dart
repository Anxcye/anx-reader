import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/widgets/ai/character_chat.dart';
import 'package:anx_reader/widgets/ai/chat_controls.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Reader implements TypedReaderBridge {
  int reads = 0;

  @override
  Future<List<String>> readSpine({required bool Function() cancelled}) async {
    reads++;
    return ['At the station. A private thought.'];
  }

  @override
  Future<({int section, String prefix})> textPosition(String cfi) async =>
      (section: 0, prefix: 'At the station. A private thought.');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'consent, choosing a perspective, cancellation and a fresh session',
      (tester) async {
    final root = Directory.systemTemp.createTempSync('anx-character-test');
    final originalPath = documentPath;
    documentPath = root.path;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    addTearDown(() {
      databaseFactory = null;
      documentPath = originalPath;
      root.deleteSync(recursive: true);
      tester.view.reset();
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 560);
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    Prefs().saveAiProviders([
      AiProvider(
          id: 'test',
          title: 'Test provider',
          model: 'model',
          url: 'https://example.invalid',
          protocol: AiProtocol.openai,
          apiKeys: [
            AiApiKey(id: 'test', key: 'test', createdAt: DateTime(2025))
          ]),
    ]);
    Prefs().selectedAiService = 'test';
    final book = Book.mock();
    final reader = _Reader();
    final prompts = <String>[];
    final stream = StreamController<String>();
    Stream<String> generate(
        AiProvider provider, String instructions, String data,
        {required bool Function() cancelled}) {
      prompts.add(instructions);
      if (prompts.length == 1) {
        return Stream.value(jsonEncode({
          'setting': 'The station',
          'narration': 'A memory',
          'cast': {'a': 'Lee'},
          'timeline': ['Childhood', 'Old age'],
        }));
      }
      if (prompts.length == 2) {
        return Stream.value(jsonEncode({
          'scenes': [
            {
              'line': 0,
              'event': 'Departure',
              'pov': 'Lee remembers',
              'views': [
                {
                  'person': 'a',
                  'name': 'Lee',
                  'moment': 'Eight',
                  'period': 'T1',
                  'state': 'Child',
                  'observed': [0]
                },
                {
                  'person': 'a',
                  'name': 'Lee',
                  'moment': 'Sixty',
                  'period': 'T2',
                  'state': 'Adult',
                  'observed': [0, 1]
                },
              ],
            }
          ]
        }));
      }
      if (data == 'Stop') return stream.stream;
      return Stream.value('I will remember.');
    }

    // SQLite uses real file I/O alongside the widget test's virtual clock.
    Future<void> settle() async {
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.byType(ui.AnxProgress).evaluate().isEmpty && i >= 3) break;
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
      await tester.pumpAndSettle();
    }

    Future<void> open() async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (_, child) => ui.AnxTheme(
            display: ui.Display.ink,
            motion: false,
            child: child!,
          ),
          home: Scaffold(
              body: CharacterChat(
            key: UniqueKey(),
            book: book,
            bridge: reader,
            cfi: 'selection',
            selection: 'A private thought.',
            generate: generate,
          )),
        ),
      ));
      await settle();
    }

    Future<void> tool(String label) async {
      await tester.tap(find
          .byWidgetPredicate((w) => w is ChatToolButton && w.label == label));
      await settle();
    }

    Future<void> send(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tool('Send message');
    }

    await open();
    expect(prompts, isEmpty);
    expect(find.textContaining('2 AI requests'), findsOneWidget);
    await tester.tap(find.text('Analyze book'));
    await settle();
    expect(find.text('Sixty'), findsOneWidget);
    await tester.tap(find.text('Eight'));
    await tester.pumpAndSettle();
    await send('Stop');
    expect(stream.hasListener, isTrue);
    stream.add('Unfinished');
    await tester.pump();
    await tool('Stop generating');
    expect(stream.hasListener, isFalse);
    expect(tester.widget<ChatComposer>(find.byType(ChatComposer)).streaming,
        isFalse);
    unawaited(stream.close());
    expect(find.text('Stop'), findsOneWidget);
    await send('Blue boat');
    expect(prompts.last, contains('At the station.'));
    expect(prompts.last, isNot(contains('private thought')));
    expect(prompts.last, isNot(contains('Unfinished')));
    expect(
        find.byWidgetPredicate(
            (w) => w is SelectableText && w.data == 'I will remember.'),
        findsOneWidget);
    await open();
    expect(reader.reads, 1);
    await tester.tap(find.text('Sixty'));
    await tester.pumpAndSettle();
    await send('Remember me?');
    expect(prompts.last, contains('Blue boat'));
    await tool('Conversation history');
    await tool('New chat');
    await send('Still remember?');
    expect(prompts.last, isNot(contains('Blue boat')));
    await tool('Conversation history');
    await tester.tap(find.text('Clear character data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Conversation history'), findsOneWidget);
    await tester.tap(find.text('Clear character data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle();
    expect(find.text('Analyze book'), findsOneWidget);
    expect(reader.reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle();
  });
}
