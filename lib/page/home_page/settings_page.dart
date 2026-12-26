import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/iap_page.dart';
import 'package:anx_reader/page/settings_page/more_settings_page.dart';
import 'package:anx_reader/providers/iap.dart';
import 'package:anx_reader/service/iap/iap_service.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/widgets/settings/about.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:anx_reader_ui/anx_ui.dart' show AnxTheme, AnxLineIcon, AnxGlyph;
import 'package:anx_reader/widgets/settings/theme_mode.dart';
import 'package:anx_reader/widgets/settings/webdav_switch.dart';
import 'package:anx_reader_ui/home_layouts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, this.controller});

  final ScrollController? controller;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final ScrollController _scrollController =
      widget.controller ?? ScrollController();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent =
        AnxTheme.maybeOf(context)?.accent ?? theme.colorScheme.primary;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListTileTheme(
              data: ListTileThemeData(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                minLeadingWidth: 24,
                horizontalTitleGap: 12,
                minTileHeight: 56,
                iconColor: accent,
                titleTextStyle: theme.textTheme.bodyLarge,
              ),
              child: SettingsBody(
                controller: _scrollController,
                primary: accent,
                wordmarkStyle: theme.textTheme.displayLarge?.copyWith(
                  color: accent,
                  fontSize: 94,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -5,
                ),
                wordmarkPadding: const EdgeInsets.fromLTRB(0, 62, 0, 26),
                groupRows: (rows) => FilledContainer(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  radius: 24,
                  child: Material(type: MaterialType.transparency, child: rows),
                ),
                divider: Divider(
                  height: 1,
                  indent: 52,
                  endIndent: 16,
                  color: AnxTheme.maybeOf(context)?.line,
                ),
                themeMode: const ChangeThemeMode(),
                webdav: webdavSwitch(context, setState, ref),
                more: const MoreSettings(),
                purchase: EnvVar.enableInAppPurchase
                    ? ListTile(
                        title: Text(L10n.of(context).iapPageTitle),
                        leading: const AnxLineIcon(AnxGlyph.star),
                        subtitle: Text(ref.watch(iapProvider).maybeWhen(
                              data: (state) => state.status.title(context),
                              orElse: () => L10n.of(context).iapStatusUnknown,
                            )),
                        onTap: () {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) => const IAPPage()));
                        },
                      )
                    : null,
                about: const About(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
