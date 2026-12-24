import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/iap_page.dart';
import 'package:anx_reader/page/settings_page/more_settings_page.dart';
import 'package:anx_reader/providers/iap.dart';
import 'package:anx_reader/service/iap/iap_service.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/widgets/settings/about.dart';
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
    return Scaffold(
      body: SettingsBody(
        controller: _scrollController,
        primary: Theme.of(context).colorScheme.primary,
        divider: const Divider(),
        themeMode: const ChangeThemeMode(),
        webdav: webdavSwitch(context, setState, ref),
        more: const MoreSettings(),
        purchase: EnvVar.enableInAppPurchase
            ? ListTile(
                title: Text(L10n.of(context).iapPageTitle),
                leading: const Icon(Icons.star_outline),
                subtitle: Text(ref.watch(iapProvider).maybeWhen(
                      data: (state) => state.status.title(context),
                      orElse: () => L10n.of(context).iapStatusUnknown,
                    )),
                onTap: () {
                  Navigator.push(context,
                      MaterialPageRoute(builder: (context) => const IAPPage()));
                },
              )
            : null,
        about: const About(),
      ),
    );
  }
}
