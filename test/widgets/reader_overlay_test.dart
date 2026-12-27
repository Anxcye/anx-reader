import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/sync_status.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/widgets/bookshelf/sync_status_bottom_sheet.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_drawer.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.root);

  final String root;

  @override
  Future<String> getApplicationDocumentsPath() async => root;

  @override
  Future<String> getApplicationSupportPath() async => root;
}

class _LocalSyncStatus extends SyncStatus {
  @override
  Future<SyncStatusModel> build() async => const SyncStatusModel(
        localOnly: [1],
        remoteOnly: [2],
        both: [3, 4, 5],
        nonExistent: [],
        downloading: [],
        uploading: [],
      );
}

void main() {
  testWidgets('sync actions stay visible on phone, large text and landscape',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('anx-sync-test');
    final oldPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(directory.path);
    addTearDown(() {
      PathProviderPlatform.instance = oldPaths;
      invalidateDocumentsPathCache();
      directory.deleteSync(recursive: true);
    });
    invalidateDocumentsPathCache();
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await tester.runAsync(() async {
      await L10n.delegate.load(const Locale('zh', 'CN'));
      await L10n.delegate.load(const Locale('en'));
      final path = await getAnxDocumentsPath();
      File('$path/databases/app_database.db').createSync(recursive: true);
    });
    tester.view.devicePixelRatio = 1;

    tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
    addTearDown(tester.view.reset);

    for (final (size, scale, locale) in [
      (const Size(390, 844), 1.0, const Locale('zh', 'CN')),
      (const Size(320, 568), 1.6, const Locale('en')),
      (const Size(520, 350), 1.2, const Locale('en')),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [syncStatusProvider.overrideWith(_LocalSyncStatus.new)],
        child: MaterialApp(
          locale: locale,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: L10n.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: ReaderComponentTheme(motion: false, child: child!),
          ),
          home: Scaffold(
            body: Builder(builder: (context) {
              return TextButton(
                onPressed: () => showSyncStatusBottomSheet(context),
                child: const Text('Open'),
              );
            }),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final l10n = L10n.of(tester.element(find.text('Open')));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final download = find.text(l10n.downloadAllBooks);
      final sync = find.text(l10n.syncNow);
      expect(download.hitTestable(), findsOneWidget);
      expect(sync.hitTestable(), findsOneWidget);
      for (final button in [
        find.ancestor(of: download, matching: find.byType(OutlinedButton)),
        find.ancestor(of: sync, matching: find.byType(FilledButton)),
      ]) {
        expect(
            tester.getRect(button).bottom, lessThanOrEqualTo(size.height - 34));
        expect(tester.getRect(button).left, greaterThanOrEqualTo(0));
        expect(tester.getRect(button).right, lessThanOrEqualTo(size.width));
      }
      expect(tester.takeException(), isNull);
      final before = tester.getRect(sync);
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -1000),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(sync), before);
      expect(download.hitTestable(), findsOneWidget);
      expect(sync.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ui.AnxSnapSheet), findsNothing);
    }
  });

  for (final display in ui.Display.values) {
    for (final dark in [false, true]) {
      testWidgets('drawer and sheet share $display material (dark=$dark)',
          (tester) async {
        final scaffold = GlobalKey<ScaffoldState>();
        await tester.pumpWidget(MaterialApp(
          theme:
              ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
          builder: (context, child) => ui.AnxTheme(
            display: display,
            motion: true,
            dark: dark,
            child: child!,
          ),
          home: Scaffold(
            key: scaffold,
            drawer: const ReaderDrawer(child: Text('Contents')),
            body:
                const ColoredBox(color: Colors.blue, child: SizedBox.expand()),
          ),
        ));
        scaffold.currentState!.openDrawer();
        await tester.pumpAndSettle();
        final surface = find.byType(ui.AnxOverlaySurface);
        expect(surface, findsOneWidget);
        final material = find.descendant(
            of: surface, matching: find.byType(ui.AnxMaterialBackdrop));
        expect(material, findsOneWidget);
        expect(
            ui.AnxMaterial.of(tester.element(material)) == ui.AnxOptics.solid,
            display != ui.Display.liquid);
        final drawer = tester.widget<Drawer>(find.byType(Drawer));
        expect(drawer.backgroundColor, Colors.transparent);
        final decoration = tester
            .widget<Container>(
              find
                  .descendant(of: surface, matching: find.byType(Container))
                  .first,
            )
            .decoration! as BoxDecoration;
        if (display == ui.Display.liquid) {
          expect(decoration.color, isNull);
          expect(decoration.gradient, isNotNull);
        } else {
          expect(decoration.color!.a, 1);
          expect(decoration.gradient, isNull);
        }
        expect(ui.AnxTheme.of(tester.element(surface)).motion,
            display != ui.Display.ink);
        expect(find.text('Contents').hitTestable(), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Contents'), findsNothing);
      });
    }
  }
}
