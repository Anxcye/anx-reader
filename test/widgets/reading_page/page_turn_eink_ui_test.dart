import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/enums/device_display_profile.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/widgets/reading_page/style_widget.dart';
import 'package:anx_reader/widgets/settings/device_display_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  for (final scale in [1.0, 1.8]) {
    testWidgets(
      'DeviceDisplayProfileCard expands E-ink refresh settings cleanly at scale $scale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: DeviceDisplayProfileCard(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('eink-refresh-settings-section')),
            findsNothing);

        final l10n =
            L10n.of(tester.element(find.byType(DeviceDisplayProfileCard)));
        await tester.tap(find.text(l10n.deviceDisplayEInk));
        await tester.pumpAndSettle();

        expect(Prefs().deviceDisplayProfile, DeviceDisplayProfile.eInk);
        expect(find.byKey(const ValueKey('eink-refresh-settings-section')),
            findsOneWidget);

        final interval5 = find.byKey(const ValueKey('eink-refresh-interval-5'));
        await tester.ensureVisible(interval5);
        await tester.tap(interval5);
        await tester.pumpAndSettle();
        expect(Prefs().eInkFullRefreshInterval, 5);

        final duration120 =
            find.byKey(const ValueKey('eink-refresh-duration-120'));
        await tester.ensureVisible(duration120);
        await tester.tap(duration120);
        await tester.pumpAndSettle();
        expect(Prefs().eInkSoftRefreshDurationMs, 120);
      },
    );
  }

  testWidgets(
    'StyleWidget exposes Cover page turn on standard display and locks No Animation on E-ink',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final tempDir = Directory.systemTemp.createTempSync('anx_font_test_');
      final originalDocumentPath = documentPath;
      documentPath = tempDir.path;
      addTearDown(() {
        documentPath = originalDocumentPath;
        tempDir.deleteSync(recursive: true);
      });
      // First render has no font directory; the E-INK render has a subdirectory
      // instead of font files. Neither case should crash the settings panel.
      final playerKey = GlobalKey<EpubPlayerState>();

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StyleWidget(
                themes: const [],
                epubPlayerKey: playerKey,
                setCurrentPage: (_) {},
                hideAppBarAndBottomBar: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Standard mode: Cover chip is interactive and updates preference
      final coverChip = find.byKey(const ValueKey('page-turn-chip-cover'));
      expect(coverChip, findsOneWidget);
      expect(find.byKey(const ValueKey('eink-page-turn-locked-banner')),
          findsNothing);

      await tester.ensureVisible(coverChip);
      await tester.tap(coverChip);
      await tester.pumpAndSettle();
      expect(Prefs().pageTurnStyle, PageTurn.cover);

      // Switch to E-ink mode: banner explains lock and stored preference stays cover
      Directory('${tempDir.path}/font/nested').createSync(recursive: true);
      await Prefs().saveDeviceDisplayProfile(DeviceDisplayProfile.eInk);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StyleWidget(
                key: const ValueKey('style-eink'),
                themes: const [],
                epubPlayerKey: playerKey,
                setCurrentPage: (_) {},
                hideAppBarAndBottomBar: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('eink-page-turn-locked-banner')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('style-eink-manual-refresh-btn')),
          findsOneWidget);
      expect(Prefs().pageTurnStyle, PageTurn.cover);
      expect(Prefs().effectivePageTurnStyle, PageTurn.noAnimation);
    },
  );
}
