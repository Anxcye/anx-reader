import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/page/settings_page/interaction.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/reading_settings.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/style_settings.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

enum ReadingSettings { theme, style }

void showMoreSettings(ReadingSettings settings) {
  final context = navigatorKey.currentContext;
  if (context == null || !context.mounted) return;
  readingPageKey.currentState?.showOrHideAppBarAndBottomBar(false);

  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

  showProgressiveSheet<void>(
    context: context,
    title: isZh ? '更多阅读设置' : L10n.of(context).readingPageReading,
    initialDetent: SheetDetent.half,
    halfFraction: 0.56,
    fullFraction: 0.94,
    showBuiltInChrome: true,
    builder: (_) => PointerInterceptor(
      child: _MoreReadingSettingsSheet(initialSettings: settings),
    ),
  );
}

class _MoreReadingSettingsSheet extends StatefulWidget {
  const _MoreReadingSettingsSheet({required this.initialSettings});

  final ReadingSettings initialSettings;

  @override
  State<_MoreReadingSettingsSheet> createState() =>
      _MoreReadingSettingsSheetState();
}

class _MoreReadingSettingsSheetState extends State<_MoreReadingSettingsSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 3,
    vsync: this,
    initialIndex: widget.initialSettings == ReadingSettings.theme ? 0 : 1,
  );

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');

    return Column(
      children: [
        TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.readingPageReading),
            Tab(text: l10n.readingPageStyle),
            Tab(text: isZh ? '交互与手势' : 'Interaction'),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: ReadingMoreSettings(),
              ),
              SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: StyleSettings(),
              ),
              InteractionSettings(),
            ],
          ),
        ),
      ],
    );
  }
}
