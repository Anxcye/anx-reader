import 'dart:async';

import 'package:anx_reader/enums/reading_info.dart';
import 'package:anx_reader/models/reading_info.dart';
import 'package:anx_reader/page/book_player/minute_clock.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsx_plus/iconsx_plus.dart';

/// Reading metadata with a single battery reading shared by all visible slots.
class ReadingInfoBar extends StatefulWidget {
  const ReadingInfoBar({
    super.key,
    required this.settings,
    required this.color,
    required this.chapterTitle,
    required this.chapterPage,
    required this.chapterPages,
    required this.bookProgress,
  });

  final ReadingInfoModel settings;
  final Color color;
  final String chapterTitle;
  final int chapterPage;
  final int chapterPages;
  final double bookProgress;

  bool get _showBattery => [
        settings.header.left,
        settings.header.center,
        settings.header.right,
        settings.footer.left,
        settings.footer.center,
        settings.footer.right,
      ].any((slot) =>
          slot == ReadingInfoEnum.battery ||
          slot == ReadingInfoEnum.batteryAndTime);

  @override
  State<ReadingInfoBar> createState() => _ReadingInfoBarState();
}

class _ReadingInfoBarState extends State<ReadingInfoBar> {
  static const _refreshInterval = Duration(minutes: 1);
  static const _unavailableRetryInterval = Duration(minutes: 5);
  int? _batteryLevel;
  Timer? _batteryTimer;
  bool _readingBattery = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshBattery());
  }

  @override
  void didUpdateWidget(covariant ReadingInfoBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._showBattery == widget._showBattery) return;
    if (widget._showBattery) {
      unawaited(_refreshBattery());
    } else {
      _batteryTimer?.cancel();
      _batteryTimer = null;
      _batteryLevel = null;
    }
  }

  Future<void> _refreshBattery() async {
    if (!widget._showBattery || _readingBattery) return;
    _readingBattery = true;
    int? nextLevel;
    var shouldRetry = true;
    try {
      final level = await Battery().batteryLevel;
      if (level >= 0 && level <= 100) nextLevel = level;
    } on MissingPluginException {
      // This build does not supply a battery plugin; no need to keep polling.
      shouldRetry = false;
    } on PlatformException {
      // Windows reports some devices without a battery the same way as a
      // failed native read. Hide this optional indicator and retry later.
    } catch (_) {
      // Other platforms can also fail with non-PlatformException errors when
      // no battery is present (e.g. macOS returning a String causing TypeError,
      // or Linux D-Bus/UPower errors). Hide this optional indicator safely.
    } finally {
      _readingBattery = false;
      if (mounted && widget._showBattery) {
        if (_batteryLevel != nextLevel) {
          setState(() => _batteryLevel = nextLevel);
        }
        if (shouldRetry) {
          _batteryTimer = Timer(
            nextLevel == null ? _unavailableRetryInterval : _refreshInterval,
            _refreshBattery,
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _batteryTimer?.cancel();
    super.dispose();
  }

  Widget _battery(TextStyle style, int level) {
    final fontSize = style.fontSize ?? 10;
    return Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(0, fontSize * 0.08, 2, 0),
          child: Text('$level',
              style: TextStyle(color: widget.color, fontSize: fontSize - 1)),
        ),
        Icon(HeroIcons.battery_0, size: fontSize * 2.7, color: widget.color),
      ],
    );
  }

  Widget _slot(ReadingInfoEnum slot, TextStyle style) {
    final level = _batteryLevel;
    switch (slot) {
      case ReadingInfoEnum.chapterTitle:
        return Text(widget.chapterTitle, style: style);
      case ReadingInfoEnum.chapterProgress:
        return Text('${widget.chapterPage}/${widget.chapterPages}',
            style: style);
      case ReadingInfoEnum.bookProgress:
        return Text('${(widget.bookProgress * 100).toStringAsFixed(2)}%',
            style: style);
      case ReadingInfoEnum.battery:
        return level == null ? const SizedBox() : _battery(style, level);
      case ReadingInfoEnum.time:
        return MinuteClock(textStyle: style);
      case ReadingInfoEnum.batteryAndTime:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (level != null) ...[
              _battery(style, level),
              const SizedBox(width: 5),
            ],
            MinuteClock(textStyle: style),
          ],
        );
      case ReadingInfoEnum.none:
        return const SizedBox(width: 30);
    }
  }

  Widget _section(ReadingInfoSectionModel settings, {required bool header}) {
    final style = TextStyle(
      color: widget.color.withAlpha(150),
      fontSize: settings.fontSize,
    );
    return Padding(
      padding: EdgeInsets.only(
        top: header ? settings.verticalMargin : 0,
        bottom: header ? 0 : settings.verticalMargin,
        left: settings.leftMargin,
        right: settings.rightMargin,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _slot(settings.left, style),
          _slot(settings.center, style),
          _slot(settings.right, style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section(widget.settings.header, header: true),
        const Spacer(),
        _section(widget.settings.footer, header: false),
      ],
    );
  }
}
