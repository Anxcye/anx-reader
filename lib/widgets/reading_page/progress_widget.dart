import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/material.dart';

class ProgressWidget extends StatefulWidget {
  final GlobalKey<EpubPlayerState> epubPlayerKey;
  final Function(bool) showOrHideAppBarAndBottomBar;

  const ProgressWidget({
    super.key,
    required this.epubPlayerKey,
    required this.showOrHideAppBarAndBottomBar,
  });

  @override
  State<ProgressWidget> createState() => _ProgressWidgetState();
}

class _ProgressWidgetState extends State<ProgressWidget> {
  Timer? _sliderTimer;
  Timer? _chapterSyncTimer;
  double _readProgress = 0.0;
  double? _originPercentage;

  @override
  void initState() {
    super.initState();
    _readProgress =
        (widget.epubPlayerKey.currentState?.percentage ?? 0.0).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _sliderTimer?.cancel();
    _chapterSyncTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.epubPlayerKey.currentState;
    final theme = Theme.of(context);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = Prefs().isEInkMode || tokens.isEInk;
    final chapterTitle = player?.chapterTitle ?? '';
    final currentPage = player?.chapterCurrentPage ?? 0;
    final totalPages = player?.chapterTotalPages ?? 0;
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final canUndoJump = _originPercentage != null &&
        (_readProgress - _originPercentage!).abs() > 0.005;
    final navBtnStyle = isEInk
        ? IconButton.styleFrom(
            minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget),
            foregroundColor: Colors.black,
            backgroundColor: Colors.white,
            side: const BorderSide(color: Colors.black, width: 1.2),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
          )
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  chapterTitle.isNotEmpty
                      ? chapterTitle
                      : L10n.of(context).readingBarProgress,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(_readProgress * 100).toStringAsFixed(1)}%',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: tokens.accentPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                style: navBtnStyle,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () {
                  _originPercentage ??= _readProgress;
                  player?.prevChapter();
                  _chapterSyncTimer?.cancel();
                  _chapterSyncTimer =
                      Timer(const Duration(milliseconds: 220), () {
                    if (!mounted) return;
                    setState(() {
                      _readProgress =
                          (player?.percentage ?? _readProgress).clamp(0.0, 1.0);
                    });
                  });
                },
              ),
              Expanded(
                child: Slider(
                  value: _readProgress.clamp(0.0, 1.0),
                  onChanged: (value) {
                    _chapterSyncTimer?.cancel();
                    setState(() {
                      _originPercentage ??= _readProgress;
                      _readProgress = value;
                    });
                    _sliderTimer?.cancel();
                    _sliderTimer = Timer(
                      const Duration(milliseconds: 100),
                      () async {
                        await player?.goToPercentage(value);
                        if (!mounted) return;
                        _chapterSyncTimer?.cancel();
                        _chapterSyncTimer =
                            Timer(const Duration(milliseconds: 250), () {
                          if (mounted) setState(() {});
                        });
                      },
                    );
                  },
                ),
              ),
              IconButton(
                style: navBtnStyle,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () {
                  _originPercentage ??= _readProgress;
                  player?.nextChapter();
                  _chapterSyncTimer?.cancel();
                  _chapterSyncTimer =
                      Timer(const Duration(milliseconds: 220), () {
                    if (!mounted) return;
                    setState(() {
                      _readProgress =
                          (player?.percentage ?? _readProgress).clamp(0.0, 1.0);
                    });
                  });
                },
              ),
            ],
          ),
          if (canUndoJump)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: OutlinedButton.icon(
                key: const ValueKey('progress-undo-jump-btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: tokens.accentPrimary,
                  backgroundColor: isEInk ? Colors.white : tokens.bgSubtle,
                  side: BorderSide(
                    color: isEInk ? Colors.black : tokens.borderHairline,
                    width: isEInk ? 1.2 : tokens.borderWidth,
                  ),
                  minimumSize: Size(
                    tokens.minTapTarget,
                    isEInk ? tokens.minTapTarget : 36,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(isEInk ? 0 : 999),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () async {
                  final origin = _originPercentage;
                  if (origin == null) return;
                  final target = origin.clamp(0.0, 1.0);
                  _sliderTimer?.cancel();
                  _chapterSyncTimer?.cancel();
                  setState(() {
                    _readProgress = target;
                    _originPercentage = null;
                  });
                  await player?.goToPercentage(target);
                },
                icon: const Icon(Icons.undo_rounded, size: 16),
                label: Text(
                  isZh
                      ? L10n.of(context).readerUndoJump(
                          ((_originPercentage! * 100).toStringAsFixed(1))
                              .toString())
                      : 'Undo jump · ${(_originPercentage! * 100).toStringAsFixed(1)}%',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          SizedBox(height: isEInk ? 10 : 4),
          Container(
            padding: isEInk ? const EdgeInsets.only(top: 10) : EdgeInsets.zero,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isEInk ? Colors.black : tokens.borderHairline,
                  width: isEInk ? 1 : tokens.borderWidth,
                ),
              ),
            ),
            child: Row(
              children: [
                ProgressDisplay(
                  mainText: currentPage.toString(),
                  subText: L10n.of(context).readingPageCurrentPage,
                ),
                ProgressDisplay(
                  mainText: totalPages.toString(),
                  subText: L10n.of(context).readingPageChapterPages,
                ),
                ProgressDisplay(
                  mainText: '${(_readProgress * 100).toStringAsFixed(1)}%',
                  subText: L10n.of(context).readingBarProgress,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProgressDisplay extends StatelessWidget {
  const ProgressDisplay({
    super.key,
    required this.mainText,
    required this.subText,
  });

  final String mainText;
  final String subText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            mainText,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subText,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
