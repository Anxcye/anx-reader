import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/eink/eink_refresh_controller.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/widgets/reading_page/eink_refresh_overlay.dart';
import 'package:flutter/material.dart';

/// Reusable device-local E-ink anti-ghosting refresh controls.
/// Designed with high-contrast monochrome borders, >=48dp touch targets, and
/// wrapping layouts so it stays readable at large text scales.
class EInkRefreshSettingsSection extends StatefulWidget {
  const EInkRefreshSettingsSection({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  State<EInkRefreshSettingsSection> createState() =>
      _EInkRefreshSettingsSectionState();
}

class _EInkRefreshSettingsSectionState
    extends State<EInkRefreshSettingsSection> {
  static const List<int> _intervalOptions = [0, 5, 10, 15, 20];
  static const List<int> _durationOptions = [60, 80, 120];

  EInkDeviceInfo? _deviceInfo;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDeviceInfo());
  }

  Future<void> _loadDeviceInfo() async {
    final info = await EInkPlatformChannel.getDeviceInfo();
    if (mounted) {
      setState(() => _deviceInfo = info);
    }
  }

  Future<void> _testFullRefresh() async {
    final activePlayer = epubPlayerKey.currentState;
    if (activePlayer != null && activePlayer.mounted) {
      await activePlayer.triggerEInkFullRefresh(manual: true);
      return;
    }
    if (AnxPlatform.isAndroid && Prefs().eInkPreferNativeRefresh) {
      final handled = await EInkPlatformChannel.tryNativeFullRefresh();
      if (handled) return;
    }
    if (!mounted) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    final runner = EInkSoftRefreshRunner();
    final entry = OverlayEntry(
      builder: (_) => Stack(
        children: [
          EInkRefreshOverlay(phaseListenable: runner.phaseNotifier),
        ],
      ),
    );
    overlay.insert(entry);
    try {
      await runner.trigger(
        blackDuration: Duration(milliseconds: Prefs().eInkSoftRefreshDurationMs),
      );
    } finally {
      entry.remove();
      runner.dispose();
    }
  }

  Widget _buildOptionChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return OutlinedButton(
      key: key,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(56, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        backgroundColor: selected ? Colors.black : Colors.white,
        foregroundColor: selected ? Colors.white : Colors.black,
        side: const BorderSide(color: Colors.black, width: 1.2),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final interval = Prefs().eInkFullRefreshInterval;
    final durationMs = Prefs().eInkSoftRefreshDurationMs;
    final hasNative = _deviceInfo?.hasNativeDriver ?? false;

    String durationLabel(int ms) => switch (ms) {
          60 => l10n.eInkSoftRefreshShort,
          120 => l10n.eInkSoftRefreshDeep,
          _ => l10n.eInkSoftRefreshStandard,
        };

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.eInkRefreshSettingsTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.eInkRefreshInterval,
          style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final count in _intervalOptions)
              _buildOptionChip(
                key: ValueKey('eink-refresh-interval-$count'),
                label: count == 0
                    ? l10n.eInkRefreshIntervalOff
                    : l10n.eInkRefreshIntervalPages(count),
                selected: interval == count,
                onTap: () {
                  setState(() {
                    Prefs().eInkFullRefreshInterval = count;
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          key: const ValueKey('eink-refresh-chapter-switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.eInkRefreshOnChapterChange),
          subtitle: Text(l10n.eInkRefreshOnChapterChangeTip),
          value: Prefs().eInkRefreshOnChapterChange,
          onChanged: (value) {
            setState(() {
              Prefs().eInkRefreshOnChapterChange = value;
            });
          },
        ),
        SwitchListTile(
          key: const ValueKey('eink-refresh-image-switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.eInkRefreshAfterImage),
          subtitle: Text(l10n.eInkRefreshAfterImageTip),
          value: Prefs().eInkRefreshAfterImage,
          onChanged: (value) {
            setState(() {
              Prefs().eInkRefreshAfterImage = value;
            });
          },
        ),
        if (AnxPlatform.isAndroid) ...[
          SwitchListTile(
            key: const ValueKey('eink-prefer-native-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.eInkPreferNativeRefresh),
            subtitle: Text(l10n.eInkPreferNativeRefreshTip),
            value: Prefs().eInkPreferNativeRefresh,
            onChanged: (value) {
              setState(() {
                Prefs().eInkPreferNativeRefresh = value;
              });
            },
          ),
        ],
        const SizedBox(height: 4),
        Text(
          hasNative
              ? l10n.eInkDriverNativeDetected(_deviceInfo!.nativeDriver)
              : l10n.eInkDriverSoftFallback,
          style: theme.textTheme.bodySmall?.copyWith(color: Colors.black87),
        ),
        if (!hasNative || !Prefs().eInkPreferNativeRefresh) ...[
          const SizedBox(height: 10),
          Text(
            l10n.eInkSoftRefreshDuration,
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ms in _durationOptions)
                _buildOptionChip(
                  key: ValueKey('eink-refresh-duration-$ms'),
                  label: durationLabel(ms),
                  selected: durationMs == ms,
                  onTap: () {
                    setState(() {
                      Prefs().eInkSoftRefreshDurationMs = ms;
                    });
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('eink-test-full-refresh-btn'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 52),
            foregroundColor: Colors.black,
            backgroundColor: Colors.white,
            side: const BorderSide(color: Colors.black, width: 1.2),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
          ),
          onPressed: () => unawaited(_testFullRefresh()),
          icon: const Icon(Icons.refresh, size: 20),
          label: Text(l10n.eInkTestFullRefresh),
        ),
      ],
    );

    if (widget.compact) {
      return Container(
        key: const ValueKey('eink-refresh-settings-section'),
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black, width: 1.2),
        ),
        child: body,
      );
    }

    return Container(
      key: const ValueKey('eink-refresh-settings-section'),
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.black, width: 1.2),
        ),
      ),
      child: body,
    );
  }
}
