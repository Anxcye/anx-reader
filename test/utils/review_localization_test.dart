import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/utils/localization/current_l10n.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/reading_page/tts_mini_player_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  tearDown(() {
    TtsHandler().sessionNotifier.value = const TtsSessionState();
  });

  testWidgets('English notes and TTS UI use localized labels', (tester) async {
    TtsHandler().sessionNotifier.value = const TtsSessionState(
      state: TtsStateEnum.paused,
      currentText: 'Example passage',
      isFollowing: false,
      sleepTimerMode: TtsSleepTimerMode.endOfChapter,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: const Scaffold(
        body: Column(children: [
          AppleNotesLoadingView(),
          TtsMiniPlayerBar(),
        ]),
      ),
    ));
    await tester.runAsync(() => lookupL10n(const Locale('en')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final l10n = L10n.of(tester.element(find.byType(TtsMiniPlayerBar)));
    expect(find.text(l10n.notesLoadingGeneric), findsOneWidget);
    expect(find.text(l10n.readerTtsReturn), findsOneWidget);
    expect(find.text(l10n.readerTtsReadHere), findsOneWidget);
    expect(find.text(l10n.readerTtsTimerBadge(l10n.readerTtsChapterEnd)),
        findsOneWidget);
    expect(find.text('回到朗读处'), findsNothing);
  });

  test('review ARB files have no duplicate top-level keys', () {
    for (final locale in ['en', 'zh', 'zh-TW', 'zh-LZH']) {
      final source = File('lib/l10n/app_$locale.arb').readAsStringSync();
      final keys = RegExp(r'^  "([^"]+)":', multiLine: true)
          .allMatches(source)
          .map((match) => match.group(1))
          .toList();
      expect(keys.toSet(), hasLength(keys.length), reason: locale);
    }
  });

  test('background services have a safe localization fallback', () {
    expect(currentL10n.readerTtsChapterFinished, contains('Chapter finished'));
    expect(Prefs().font.path, 'book');
  });

  test(
      'new notes, TTS and settings keys have explicit Traditional translations',
      () {
    Map<String, dynamic> arb(String locale) => jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>;
    final english = arb('en');
    for (final locale in ['zh', 'zh-TW', 'zh-LZH']) {
      final translated = arb(locale);
      for (final key in english.keys.where((key) =>
          key.startsWith('readerTts') ||
          key.startsWith('notes') ||
          key.startsWith('eInk') ||
          const {
            'settingsRefreshManual',
            'settingsClassicTurn',
            'settingsPrecisionSelect',
            'settingsVisualDisplay',
            'settingsReadingInteraction',
            'settingsAppearanceAndTheme',
            'settingsDeviceEink',
            'settingsHomeBookshelf',
            'settingsInteractionGestures',
            'settingsTypographyRules',
          }.contains(key))) {
        expect(translated, contains(key), reason: '$locale is missing $key');
        final placeholders = RegExp(r'\{(arg\d+)\}')
            .allMatches(english[key] as String)
            .map((match) => match.group(1))
            .toSet();
        final translatedPlaceholders = RegExp(r'\{(arg\d+)\}')
            .allMatches(translated[key] as String)
            .map((match) => match.group(1))
            .toSet();
        expect(translatedPlaceholders, placeholders, reason: '$locale: $key');
      }
    }
  });
}
