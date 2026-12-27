import 'package:flutter/material.dart';
import 'advanced_samples.dart';
import 'reader_pages.dart';
import 'line_icon_gallery.dart';
import 'l10n/generated/strings.dart';
import 'preview.dart';
import 'widgets/theme.dart' show AnxTheme;

void main() {
  final mode = Uri.base.queryParameters['mode'];
  final page = Uri.base.queryParameters['page'];
  final ink = mode == 'ink';
  final Widget? demo = switch (page) {
    'advanced' => AdvancedSamples(ink: ink),
    'study' => ReaderPagesPreview(compareStyles: true, ink: ink),
    'layout' || 'shelf' || 'settings' || 'stats' => ReaderPagesPreview(
      ink: ink,
      highMaterial: mode != 'soft',
      initialRadius: AnxTheme.defaultCornerRadius.round(),
      initialPage: switch (page) {
        'stats' => ReaderPage.statistics,
        'settings' => ReaderPage.settings,
        _ => ReaderPage.shelf,
      },
    ),
    'icons' => LineIconGallery(ink: ink),
    _ => null,
  };
  if (demo != null) {
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Anx UI',
        theme: ThemeData(fontFamily: 'AnxSans'),
        locale: Uri.base.queryParameters['lang'] == 'en'
            ? const Locale('en')
            : const Locale('zh', 'CN'),
        localizationsDelegates: Strings.localizationsDelegates,
        supportedLocales: Strings.supportedLocales,
        home: demo,
      ),
    );
    return;
  }
  runApp(
    PreviewApp(
      initialMode: Display.values.where((d) => d.name == mode).firstOrNull,
    ),
  );
}

class PreviewApp extends StatelessWidget {
  const PreviewApp({super.key, this.initialMode});
  final Display? initialMode;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Anx UI',
    color: const Color(0xff344cec),
    debugShowCheckedModeBanner: false,
    locale: Uri.base.queryParameters['lang'] == 'en'
        ? const Locale('en')
        : const Locale('zh', 'CN'),
    localizationsDelegates: Strings.localizationsDelegates,
    supportedLocales: Strings.supportedLocales,
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: PreviewPage(initialMode: initialMode),
  );
}
