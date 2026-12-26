import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_tab_view.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/other_settings.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/reading_settings.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/style_settings.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

enum ReadingSettings { theme, style }

void showMoreSettings(ReadingSettings settings) {
  readingPageKey.currentState!.showOrHideAppBarAndBottomBar(false);
  showReaderDialog<void>(
    context: navigatorKey.currentContext,
    builder: (context) => ReadingSettingsPanel(initial: settings),
  );
}

class ReadingSettingsPanel extends StatelessWidget {
  const ReadingSettingsPanel({required this.initial, super.key});
  final ReadingSettings initial;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SizedBox(
      width: 620,
      height: MediaQuery.sizeOf(context).height * .74,
      child: PointerInterceptor(
        child: ui.AnxPanel(
            overlay: true,
            child: Material(
              type: MaterialType.transparency,
              child: ReaderTabView(
                initialIndex: initial == ReadingSettings.theme ? 0 : 1,
                labels: [
                  l10n.readingPageReading,
                  l10n.readingPageStyle,
                  l10n.readingPageOther
                ],
                children: const [
                  SingleChildScrollView(
                      key: PageStorageKey('reading'),
                      primary: false,
                      child: ReadingMoreSettings()),
                  SingleChildScrollView(
                      key: PageStorageKey('style'),
                      primary: false,
                      child: StyleSettings()),
                  SingleChildScrollView(
                      key: PageStorageKey('other'),
                      primary: false,
                      child: OtherSettings()),
                ],
              ),
            )),
      ),
    );
  }
}
