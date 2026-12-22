import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/tts_immersive_page.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/widgets/reading_page/tts_mini_player_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Book _sampleBook() => Book(
      id: 1,
      title: '聪明的投资者',
      coverPath: '',
      filePath: 'book.epub',
      lastReadPosition: '',
      readingPercentage: 0.2,
      author: '本杰明·格雷厄姆',
      isDeleted: false,
      rating: 5,
      groupId: 0,
      createTime: DateTime(2026),
      updateTime: DateTime(2026),
    );

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  tearDown(() {
    TtsHandler().sessionNotifier.value = const TtsSessionState();
  });

  testWidgets('TtsMiniPlayerBar shows free-browse actions when not following',
      (tester) async {
    TtsHandler().sessionNotifier.value = const TtsSessionState(
      state: TtsStateEnum.playing,
      currentText: '股市短期是投票机，长期是称重机。',
      chapterTitle: '第8章 投资者与市场波动',
      isFollowing: false,
      sleepTimerMode: TtsSleepTimerMode.endOfChapter,
    );

    var panelOpened = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: TtsMiniPlayerBar(
              onOpenPanel: () => panelOpened = true,
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => lookupL10n(const Locale('zh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('回到朗读处'), findsOneWidget);
    expect(find.text('从当前页朗读'), findsOneWidget);
    expect(find.text('股市短期是投票机，长期是称重机。'), findsOneWidget);
    expect(find.text(' · 定时 本章末'), findsOneWidget);

    await tester.tap(find.text('股市短期是投票机，长期是称重机。'));
    expect(panelOpened, isTrue);

    // Live rate updates in sessionNotifier propagate immediately to mini-bar.
    TtsHandler().sessionNotifier.value =
        TtsHandler().sessionNotifier.value.copyWith(rate: 1.5);
    await tester.runAsync(() => lookupL10n(const Locale('zh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('语速 1.5×'), findsOneWidget);
  });

  testWidgets('TtsImmersivePage renders 3-line lyrics and respects E-INK mode',
      (tester) async {
    TtsHandler().sessionNotifier.value = const TtsSessionState(
      state: TtsStateEnum.playing,
      prevText: '这是上一句朗读内容。',
      currentText: '这是当前正在朗读的核心句子。',
      nextText: '这是下一句预告内容。',
      chapterTitle: '第一章 投资与投机',
      sleepTimerMode: TtsSleepTimerMode.minutes,
      sleepRemaining: Duration(minutes: 15),
    );

    final einkTheme = ThemeData(
      colorScheme: const ColorScheme.light(
        primary: Colors.black,
        secondary: Colors.black,
        surface: Colors.white,
        onSurface: Colors.black,
      ),
      scaffoldBackgroundColor: Colors.white,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: einkTheme,
        home: TtsImmersivePage(book: _sampleBook()),
      ),
    );
    await tester.runAsync(() => lookupL10n(const Locale('zh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('回到正文'), findsOneWidget);
    expect(find.text('这是上一句朗读内容。'), findsOneWidget);
    expect(find.text('这是当前正在朗读的核心句子。'), findsOneWidget);
    expect(find.text('这是下一句预告内容。'), findsOneWidget);
    expect(find.text('定时 15:00'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('TtsMiniPlayerBar surfaces error recovery and buffering states',
      (tester) async {
    TtsHandler().sessionNotifier.value = const TtsSessionState(
      state: TtsStateEnum.paused,
      currentText: '一段测试文本',
      errorMessage: 'API Key 无效',
    );

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: TtsMiniPlayerBar(),
          ),
        ),
      ),
    );
    await tester.runAsync(() => lookupL10n(const Locale('zh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('API Key 无效'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('系统'), findsOneWidget);

    TtsHandler().sessionNotifier.value = const TtsSessionState(
      state: TtsStateEnum.playing,
      isBuffering: true,
    );
    await tester.runAsync(() => lookupL10n(const Locale('zh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('正在合成语音…'), findsOneWidget);
  });
}
