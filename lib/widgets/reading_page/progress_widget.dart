import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/providers/current_reading.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProgressWidget extends ConsumerStatefulWidget {
  final GlobalKey<EpubPlayerState> epubPlayerKey;
  final Function(bool) showOrHideAppBarAndBottomBar;

  const ProgressWidget({
    super.key,
    required this.epubPlayerKey,
    required this.showOrHideAppBarAndBottomBar,
  });

  @override
  ConsumerState<ProgressWidget> createState() => _ProgressWidgetState();
}

class _ProgressWidgetState extends ConsumerState<ProgressWidget> {
  double? _preview;

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(currentReadingProvider);
    final player = widget.epubPlayerKey.currentState;
    if (player == null) return const SizedBox.shrink();
    final current = position.percentage ?? player.percentage;
    final progress = _preview ?? current;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Text(
            position.chapterTitle ?? player.chapterTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontFamily: 'SourceHanSerif',
              fontWeight: FontWeight.bold,
            ),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: player.prevChapter,
              ),
              Expanded(
                child: ReaderSlider(
                  label: L10n.of(context).readingPageReadingInfoBookProgress,
                  value: progress,
                  format: (value) => '${(value * 100).toStringAsFixed(1)}%',
                  onChanged: (value) => setState(
                      () => _preview = value == current ? null : value),
                  onChangeEnd: (value) async {
                    try {
                      await player.goToPercentage(value);
                    } finally {
                      if (mounted && _preview == value) {
                        setState(() => _preview = null);
                      }
                    }
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: player.nextChapter,
              ),
            ],
          ),
          Row(
            children: [
              ProgressDisplay(
                mainText:
                    (position.chapterCurrentPage ?? player.chapterCurrentPage)
                        .toString(),
                subText: L10n.of(context).readingPageCurrentPage,
              ),
              ProgressDisplay(
                mainText:
                    (position.chapterTotalPages ?? player.chapterTotalPages)
                        .toString(),
                subText: L10n.of(context).readingPageChapterPages,
              ),
              ProgressDisplay(
                mainText: (progress * 100).toStringAsFixed(2),
                subText: '%',
              ),
            ],
          ),
          const SizedBox(height: 10),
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
    return Expanded(
      child: Column(
        children: [
          Text(
            mainText,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontFamily: 'SourceHanSerif',
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            subText,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              fontFamily: 'SourceHanSerif',
              fontWeight: FontWeight.w300,
            ),
          )
        ],
      ),
    );
  }
}
