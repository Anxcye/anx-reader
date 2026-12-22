import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/widgets/settings/device_display_profile.dart';
import 'package:anx_reader/widgets/settings/eink_refresh_settings.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:flutter/material.dart';

/// Dedicated Display Hardware Profile & E-INK Refresh Settings (Settings 1.2).
class DisplayEInkSettings extends StatelessWidget {
  const DisplayEInkSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Prefs(),
      builder: (context, _) {
        final l10n = L10n.of(context);
        final tokens = AnxEditorialTokens.of(context);
        final isEInk = Prefs().isEInkMode || tokens.isEInk;
        final isZh = Localizations.localeOf(context)
            .languageCode
            .toLowerCase()
            .startsWith('zh');

        return settingsSections(
          sections: [
            SettingsSection(
              title: Text(l10n.settingsDeviceDisplayProfile),
              tiles: [
                const CustomSettingsTile(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: DeviceDisplayProfileCard(
                      showRefreshSettings: false,
                      showCardFrame: false,
                    ),
                  ),
                ),
                if (isEInk)
                  CustomSettingsTile(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.black, width: 1.5),
                        ),
                        child: Text(
                          isZh
                              ? '已启用墨水屏优化（纯黑白高对比、关闭动画与背景图），您原有的 OLED 配色与翻页偏好已安全暂存，切回标准屏幕即自动还原。'
                              : 'E-INK optimization active (monochrome contrast, zero animations). Your OLED colors and turn preferences are preserved and restored when switching back.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Colors.black,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (isEInk)
              SettingsSection(
                title: Text(l10n.deviceDisplayEInk),
                tiles: const [
                  CustomSettingsTile(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: EInkRefreshSettingsSection(),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}
