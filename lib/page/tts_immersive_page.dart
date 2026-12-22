import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/providers/book_toc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/tts_ambient_audio.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/service/tts/tts_service.dart' as tts_svc;
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/reading_page/tts_voice_picker_sheet.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

/// State 3 of the redesigned TTS UX:
/// Full-screen "专注听书" immersive audiobook screen inspired by Apple Music &
/// WeRead, featuring book artwork, full-chapter scrollable synced transcript
/// (with automatic graceful fallback to 3-line lyrics), chapter sentence
/// scrubber, ambient sound selector, voice picker, and 1-tap return to book.
class TtsImmersivePage extends StatefulWidget {
  const TtsImmersivePage({
    super.key,
    required this.book,
  });

  final Book book;

  @override
  State<TtsImmersivePage> createState() => _TtsImmersivePageState();
}

class _TtsImmersivePageState extends State<TtsImmersivePage> {
  static const _speedPresets = <double>[0.6, 0.8, 1.0, 1.2, 1.5, 1.8, 2.0];

  final ItemScrollController _transcriptScrollController =
      ItemScrollController();
  final ItemPositionsListener _transcriptPositionsListener =
      ItemPositionsListener.create();

  List<TtsChapterSentence> _chapterSentences = const [];
  String _loadedChapterTitle = '';
  int _lastAutoScrolledIndex = -1;
  bool _userScrolledTranscript = false;
  int? _draggingSentenceIndex;

  @override
  void initState() {
    super.initState();
    _loadChapterSentences();
    TtsHandler().sessionNotifier.addListener(_onSessionUpdated);
  }

  @override
  void dispose() {
    TtsHandler().sessionNotifier.removeListener(_onSessionUpdated);
    super.dispose();
  }

  void _onSessionUpdated() {
    if (!mounted) return;
    final session = TtsHandler().sessionNotifier.value;
    if (session.chapterTitle.isNotEmpty &&
        session.chapterTitle != _loadedChapterTitle) {
      _loadChapterSentences();
      return;
    }
    _maybeAutoScrollToActive(session);
  }

  Future<void> _loadChapterSentences() async {
    final player = epubPlayerKey.currentState;
    if (player == null) return;
    final result = await player.ttsGetChapterSentences();
    if (!mounted) return;
    setState(() {
      _chapterSentences = result.sentences;
      _loadedChapterTitle = TtsHandler().sessionNotifier.value.chapterTitle;
      _lastAutoScrolledIndex = -1;
      _userScrolledTranscript = false;
    });
    if (_chapterSentences.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final idx = _resolveActiveIndex(TtsHandler().sessionNotifier.value);
        if (idx >= 0 && _transcriptScrollController.isAttached) {
          _transcriptScrollController.jumpTo(index: idx, alignment: 0.35);
          _lastAutoScrolledIndex = idx;
        }
      });
    }
  }

  int _resolveActiveIndex(TtsSessionState session) {
    if (_chapterSentences.isEmpty) return -1;
    if (session.currentCfi != null && session.currentCfi!.isNotEmpty) {
      final byCfi =
          _chapterSentences.indexWhere((s) => s.cfi == session.currentCfi);
      if (byCfi >= 0) return byCfi;
    }
    final byIndex =
        _chapterSentences.indexWhere((s) => s.index == session.sentenceIndex);
    if (byIndex >= 0) return byIndex;
    final trimmed = session.currentText.trim();
    if (trimmed.isNotEmpty) {
      final byText = _chapterSentences.indexWhere((s) => s.text == trimmed);
      if (byText >= 0) return byText;
    }
    return 0;
  }

  void _maybeAutoScrollToActive(TtsSessionState session) {
    if (_chapterSentences.isEmpty || _userScrolledTranscript) return;
    final idx = _resolveActiveIndex(session);
    if (idx < 0 || idx == _lastAutoScrolledIndex) return;
    if (!_transcriptScrollController.isAttached) return;
    _lastAutoScrolledIndex = idx;
    final reduceMotion = Prefs().isEInkMode || Prefs().reduceMotion;
    if (reduceMotion) {
      _transcriptScrollController.jumpTo(index: idx, alignment: 0.35);
    } else {
      _transcriptScrollController.scrollTo(
        index: idx,
        alignment: 0.35,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String _serviceLabel(BuildContext context) {
    final serviceId = Prefs().ttsService;
    if (serviceId == 'system') return L10n.of(context).readerTtsSystemVoice;
    return tts_svc.getTtsService(serviceId).getLabel(context);
  }

  Future<void> _returnToText() async {
    await TtsHandler().snapToCurrentPosition();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isEInk
        ? Colors.white
        : (isDark ? const Color(0xFF0E0E10) : const Color(0xFFF6F6F9));
    final textColor = isEInk ? Colors.black : theme.colorScheme.onSurface;
    final secondary = appleSecondaryLabelColor(context);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: ValueListenableBuilder<TtsSessionState>(
          valueListenable: TtsHandler().sessionNotifier,
          builder: (context, session, _) {
            final chapter = session.chapterTitle.trim().isNotEmpty
                ? session.chapterTitle.trim()
                : widget.book.title;
            final timerLabel = session
                .sleepTimerBadgeLabelFor(L10n.of(context).readerTtsChapterEnd);
            final activeTranscriptIndex = _resolveActiveIndex(session);
            final totalSentences = _chapterSentences.isNotEmpty
                ? _chapterSentences.length
                : session.totalSentences;
            final currentSentenceNum = activeTranscriptIndex >= 0
                ? activeTranscriptIndex + 1
                : (session.sentenceIndex + 1);

            return Column(
              children: [
                // Top navigation bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: _returnToText,
                        icon: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 24,
                          color: textColor,
                        ),
                        label: Text(
                          L10n.of(context).readerTtsBackToText,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (timerLabel.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isEInk
                                ? Colors.black
                                : theme.colorScheme.primary
                                    .withValues(alpha: 0.12),
                            borderRadius:
                                BorderRadius.circular(isEInk ? 0 : 14),
                          ),
                          child: Text(
                            L10n.of(context)
                                .readerTtsTimerValue((timerLabel).toString()),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isEInk
                                  ? Colors.white
                                  : theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      IconButton(
                        tooltip: L10n.of(context).readerTtsContents,
                        onPressed: _showTocSheet,
                        icon: Icon(
                          Icons.format_list_bulleted_rounded,
                          size: 22,
                          color: secondary,
                        ),
                      ),
                      IconButton(
                        tooltip: L10n.of(context).readerTtsAmbient,
                        onPressed: _showAmbientSheet,
                        icon: Icon(
                          session.ambientPreset != 'off'
                              ? Icons.spa_rounded
                              : Icons.spa_outlined,
                          size: 22,
                          color: session.ambientPreset != 'off'
                              ? (isEInk
                                  ? Colors.black
                                  : theme.colorScheme.primary)
                              : secondary,
                        ),
                      ),
                    ],
                  ),
                ),

                // Compact Cover + Book Title / Chapter header
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
                  child: Row(
                    children: [
                      Container(
                        decoration: isEInk
                            ? BoxDecoration(
                                border:
                                    Border.all(color: Colors.black, width: 1.5),
                              )
                            : BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.45 : 0.14,
                                    ),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                        child: BookCover(
                          book: widget.book,
                          width: 60,
                          height: 84,
                          radius: isEInk ? 0 : 10,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.book.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17.5,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              chapter,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: secondary),
                            ),
                            if (totalSentences > 0) ...[
                              const SizedBox(height: 4),
                              Text(
                                L10n.of(context).readerTtsChapterProgress(
                                    (currentSentenceNum).toString(),
                                    (totalSentences).toString()),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: secondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Inline error recovery card if synthesis failed
                if (session.hasError)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                    child: AppleNoteSurfaceCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color:
                                isEInk ? Colors.black : theme.colorScheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              session.errorMessage!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isEInk
                                    ? Colors.black
                                    : theme.colorScheme.error,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => TtsHandler().retryAfterError(),
                            child: Text(L10n.of(context).notesRetry),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Full-chapter scrollable synced transcript OR 3-line fallback
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _chapterSentences.isNotEmpty
                        ? _buildFullChapterTranscript(
                            context,
                            session,
                            activeTranscriptIndex,
                            isEInk,
                            secondary,
                          )
                        : _buildThreeLineFallback(
                            context,
                            session,
                            isEInk,
                            secondary,
                          ),
                  ),
                ),

                // Chapter sentence progress scrubber (when chapter list is loaded)
                if (_chapterSentences.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_draggingSentenceIndex != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              L10n.of(context).readerTtsSentencePreview(
                                  (_draggingSentenceIndex! + 1).toString(),
                                  (_chapterSentences[_draggingSentenceIndex!]
                                          .text)
                                      .toString()),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isEInk
                                    ? Colors.black
                                    : theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        Row(
                          children: [
                            Text(
                              '${(_draggingSentenceIndex ?? (activeTranscriptIndex >= 0 ? activeTranscriptIndex : 0)) + 1}',
                              style:
                                  TextStyle(fontSize: 11.5, color: secondary),
                            ),
                            Expanded(
                              child: Slider(
                                value: (_draggingSentenceIndex ??
                                        (activeTranscriptIndex >= 0
                                            ? activeTranscriptIndex
                                            : 0))
                                    .toDouble()
                                    .clamp(
                                      0.0,
                                      (_chapterSentences.length - 1).toDouble(),
                                    ),
                                min: 0.0,
                                max: (_chapterSentences.length - 1).toDouble(),
                                onChanged: (val) {
                                  setState(() {
                                    _draggingSentenceIndex = val.round().clamp(
                                          0,
                                          _chapterSentences.length - 1,
                                        );
                                  });
                                },
                                onChangeEnd: (val) {
                                  final idx = val.round().clamp(
                                        0,
                                        _chapterSentences.length - 1,
                                      );
                                  final target = _chapterSentences[idx];
                                  setState(() {
                                    _draggingSentenceIndex = null;
                                    _userScrolledTranscript = false;
                                  });
                                  if (target.cfi != null &&
                                      target.cfi!.isNotEmpty) {
                                    TtsHandler().startFromCfi(target.cfi!);
                                  }
                                },
                              ),
                            ),
                            Text(
                              '${_chapterSentences.length}',
                              style:
                                  TextStyle(fontSize: 11.5, color: secondary),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 10),

                // Primary Transport Row (accurate sentence vs chapter icons)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _TransportIconButton(
                        icon: Icons.skip_previous_rounded,
                        tooltip: L10n.of(context).readerTtsPrevChapter,
                        onTap: () => TtsHandler().playPrevChapter(),
                      ),
                      _TransportIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: L10n.of(context).readerTtsPrevSentence,
                        iconSize: 34,
                        onTap: () => TtsHandler().playPrevious(),
                      ),
                      GestureDetector(
                        onTap: () {
                          if (session.isPlaying) {
                            audioHandler.pause();
                          } else {
                            audioHandler.play();
                          }
                        },
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: isEInk
                                ? Colors.black
                                : theme.colorScheme.primary,
                            shape:
                                isEInk ? BoxShape.rectangle : BoxShape.circle,
                            border: isEInk
                                ? Border.all(color: Colors.black, width: 1.5)
                                : null,
                          ),
                          child: session.isBuffering
                              ? Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.8,
                                    color: isEInk
                                        ? Colors.white
                                        : theme.colorScheme.onPrimary,
                                  ),
                                )
                              : Icon(
                                  session.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 38,
                                  color: isEInk
                                      ? Colors.white
                                      : theme.colorScheme.onPrimary,
                                ),
                        ),
                      ),
                      _TransportIconButton(
                        icon: Icons.chevron_right_rounded,
                        tooltip: L10n.of(context).readerTtsNextSentence,
                        iconSize: 34,
                        onTap: () => TtsHandler().playNext(),
                      ),
                      _TransportIconButton(
                        icon: Icons.skip_next_rounded,
                        tooltip: L10n.of(context).readerTtsNextChapter,
                        onTap: () => TtsHandler().playNextChapter(),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Bottom utility bar: Speed / Sleep Timer / Voice / Stop
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _UtilityButton(
                        icon: Icons.speed_rounded,
                        label: L10n.of(context).readerTtsRateValue(
                            (session.rate.toStringAsFixed(1)).toString()),
                        onTap: _showSpeedSheet,
                      ),
                      _UtilityButton(
                        icon: Icons.bedtime_outlined,
                        label: timerLabel.isEmpty
                            ? L10n.of(context).readerTtsSleepTimer
                            : timerLabel,
                        active: timerLabel.isNotEmpty,
                        onTap: _showTimerSheet,
                      ),
                      _UtilityButton(
                        icon: Icons.record_voice_over_outlined,
                        label: _serviceLabel(context),
                        onTap: _showVoiceSheet,
                      ),
                      _UtilityButton(
                        icon: Icons.stop_circle_outlined,
                        label: L10n.of(context).readerTtsEnd,
                        onTap: () async {
                          final navigator = Navigator.of(context);
                          await audioHandler.stop();
                          if (mounted) navigator.pop();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFullChapterTranscript(
    BuildContext context,
    TtsSessionState session,
    int activeIndex,
    bool isEInk,
    Color secondary,
  ) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        AppleNoteSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              if (!_userScrolledTranscript) {
                setState(() => _userScrolledTranscript = true);
              }
              return false;
            },
            child: ScrollablePositionedList.builder(
              itemScrollController: _transcriptScrollController,
              itemPositionsListener: _transcriptPositionsListener,
              itemCount: _chapterSentences.length,
              padding: const EdgeInsets.symmetric(vertical: 28),
              itemBuilder: (context, index) {
                final sentence = _chapterSentences[index];
                final isCurrent = index == activeIndex;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (sentence.cfi != null && sentence.cfi!.isNotEmpty) {
                      setState(() => _userScrolledTranscript = false);
                      TtsHandler().startFromCfi(sentence.cfi!);
                    }
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: isCurrent
                        ? BoxDecoration(
                            color: isEInk
                                ? Colors.black
                                : theme.colorScheme.primary
                                    .withValues(alpha: 0.10),
                            borderRadius:
                                BorderRadius.circular(isEInk ? 0 : 12),
                          )
                        : null,
                    child: Text(
                      sentence.text,
                      style: TextStyle(
                        fontSize: isCurrent ? 17 : 14.5,
                        height: 1.6,
                        fontWeight:
                            isCurrent ? FontWeight.w700 : FontWeight.w400,
                        color: isCurrent
                            ? (isEInk
                                ? Colors.white
                                : theme.colorScheme.onSurface)
                            : (isEInk
                                ? const Color(0xFF444444)
                                : secondary.withValues(alpha: 0.78)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (_userScrolledTranscript)
          Positioned(
            right: 14,
            bottom: 14,
            child: FilledButton.tonalIcon(
              onPressed: () {
                setState(() => _userScrolledTranscript = false);
                if (activeIndex >= 0 &&
                    _transcriptScrollController.isAttached) {
                  _transcriptScrollController.scrollTo(
                    index: activeIndex,
                    alignment: 0.35,
                    duration: const Duration(milliseconds: 300),
                  );
                }
              },
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: Text(L10n.of(context).readerTtsBackToSentence),
            ),
          ),
      ],
    );
  }

  Widget _buildThreeLineFallback(
    BuildContext context,
    TtsSessionState session,
    bool isEInk,
    Color secondary,
  ) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: _returnToText,
      behavior: HitTestBehavior.opaque,
      child: AppleNoteSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (session.prevText.trim().isNotEmpty) ...[
                  Text(
                    session.prevText.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: isEInk
                          ? const Color(0xFF555555)
                          : secondary.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Text(
                  session.currentText.trim().isNotEmpty
                      ? session.currentText.trim()
                      : L10n.of(context).readerTtsWaiting,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17.5,
                    height: 1.65,
                    fontWeight: FontWeight.w700,
                    color: isEInk ? Colors.black : theme.colorScheme.onSurface,
                  ),
                ),
                if (session.nextText.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    session.nextText.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: isEInk
                          ? const Color(0xFF555555)
                          : secondary.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<({TocItem item, int depth})> _flattenToc(
    List<TocItem> items, [
    int depth = 0,
  ]) {
    final flat = <({TocItem item, int depth})>[];
    for (final item in items) {
      flat.add((item: item, depth: depth));
      if (item.subitems.isNotEmpty) {
        flat.addAll(_flattenToc(item.subitems, depth + 1));
      }
    }
    return flat;
  }

  Future<void> _showTocSheet() async {
    final player = epubPlayerKey.currentState;
    List<TocItem> tocItems = const [];
    try {
      tocItems = ProviderScope.containerOf(context, listen: false)
          .read(bookTocProvider);
    } catch (_) {}
    final flatToc = _flattenToc(tocItems);
    final isEInk = isSettingsEInkMode(context);
    final currentTitle = TtsHandler().sessionNotifier.value.chapterTitle.trim();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor:
          isEInk ? Colors.white : appleGroupedBackgroundColor(context),
      shape: isEInk
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
              side: BorderSide(color: Colors.black, width: 1.5),
            )
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.72,
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                child: Text(
                  L10n.of(context)
                      .readerTtsContentsCount((flatToc.length).toString()),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: flatToc.isEmpty
                    ? Center(
                        child: Text(
                          L10n.of(context).readerTtsNoContents,
                          style: TextStyle(
                            color: appleSecondaryLabelColor(context),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                        itemCount: flatToc.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          thickness: 0.5,
                          color: appleGroupedDividerColor(context),
                        ),
                        itemBuilder: (context, index) {
                          final entry = flatToc[index];
                          final isCurrent = currentTitle.isNotEmpty &&
                              entry.item.label.trim() == currentTitle;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.only(
                              left: 8.0 + (entry.depth.clamp(0, 3) * 14.0),
                              right: 8,
                            ),
                            title: Text(
                              entry.item.label.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isCurrent
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: isCurrent
                                    ? (isEInk
                                        ? Colors.black
                                        : Theme.of(context).colorScheme.primary)
                                    : null,
                              ),
                            ),
                            trailing: isCurrent
                                ? Icon(
                                    Icons.volume_up_rounded,
                                    size: 18,
                                    color: isEInk
                                        ? Colors.black
                                        : Theme.of(context).colorScheme.primary,
                                  )
                                : null,
                            onTap: () async {
                              Navigator.pop(ctx);
                              if (player == null) return;
                              player.goToHref(entry.item.href);
                              await Future<void>.delayed(
                                const Duration(milliseconds: 350),
                              );
                              await TtsHandler().startFromCurrentPage();
                              await _loadChapterSentences();
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAmbientSheet() async {
    final isEInk = isSettingsEInkMode(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor:
          isEInk ? Colors.white : appleGroupedBackgroundColor(context),
      shape: isEInk
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
              side: BorderSide(color: Colors.black, width: 1.5),
            )
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
      builder: (ctx) => ValueListenableBuilder<TtsSessionState>(
        valueListenable: TtsHandler().sessionNotifier,
        builder: (_, session, __) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.of(context).readerTtsAmbient,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in TtsAmbientPreset.presets)
                      AppleNotesFilterPill(
                        label: preset.label,
                        selected: session.ambientPreset == preset.id,
                        onTap: () => TtsHandler().setAmbientPreset(preset.id),
                      ),
                  ],
                ),
                if (session.ambientPreset != 'off') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(L10n.of(context).readerTtsVolume,
                          style: TextStyle(fontSize: 13)),
                      Expanded(
                        child: Slider(
                          value: session.ambientVolume.clamp(0.0, 1.0),
                          min: 0.0,
                          max: 1.0,
                          divisions: 10,
                          onChanged: (v) => TtsHandler().setAmbientVolume(v),
                        ),
                      ),
                      Text(
                        '${(session.ambientVolume * 100).round()}%',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showSpeedSheet() async {
    final isEInk = isSettingsEInkMode(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor:
          isEInk ? Colors.white : appleGroupedBackgroundColor(context),
      shape: isEInk
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
              side: BorderSide(color: Colors.black, width: 1.5),
            )
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final current = TtsHandler().rate;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L10n.of(context).readerTtsReadingRate(
                        (current.toStringAsFixed(1)).toString()),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in _speedPresets)
                        AppleNotesFilterPill(
                          label: '${preset.toStringAsFixed(1)}×',
                          selected: (current - preset).abs() < 0.05,
                          onTap: () {
                            TtsHandler().rate = preset;
                            setSheetState(() {});
                            if (mounted) setState(() {});
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showTimerSheet() async {
    final isEInk = isSettingsEInkMode(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor:
          isEInk ? Colors.white : appleGroupedBackgroundColor(context),
      shape: isEInk
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
              side: BorderSide(color: Colors.black, width: 1.5),
            )
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
      builder: (ctx) {
        final session = TtsHandler().sessionNotifier.value;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  L10n.of(context).readerTtsSleepTimer,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppleNotesFilterPill(
                      label: L10n.of(context).readerTtsOff,
                      selected: session.sleepTimerMode == TtsSleepTimerMode.off,
                      onTap: () {
                        TtsHandler().cancelSleepTimer();
                        Navigator.pop(ctx);
                      },
                    ),
                    for (final mins in const [15, 30, 45, 60])
                      AppleNotesFilterPill(
                        label: L10n.of(context)
                            .readerTtsMinutes((mins).toString()),
                        selected: session.sleepTimerMode ==
                                TtsSleepTimerMode.minutes &&
                            session.sleepTimerMinutes == mins,
                        onTap: () {
                          TtsHandler().setSleepTimerMinutes(mins);
                          Navigator.pop(ctx);
                        },
                      ),
                    AppleNotesFilterPill(
                      label: L10n.of(context).readerTtsReadToChapterEnd,
                      selected: session.sleepTimerMode ==
                          TtsSleepTimerMode.endOfChapter,
                      onTap: () {
                        TtsHandler().setSleepTimerEndOfChapter();
                        Navigator.pop(ctx);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showVoiceSheet() async {
    await TtsVoicePickerSheet.show(
      context,
      sampleText: TtsHandler().sessionNotifier.value.currentText,
    );
    if (mounted) setState(() {});
  }
}

class _TransportIconButton extends StatelessWidget {
  const _TransportIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconSize = 30,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    return IconButton(
      tooltip: tooltip,
      iconSize: iconSize,
      constraints: BoxConstraints.tightFor(
        width: isEInk ? 56 : 48,
        height: isEInk ? 56 : 48,
      ),
      color: isEInk ? Colors.black : Theme.of(context).colorScheme.onSurface,
      onPressed: onTap,
      icon: Icon(icon),
    );
  }
}

class _UtilityButton extends StatelessWidget {
  const _UtilityButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final theme = Theme.of(context);
    final color = active
        ? (isEInk ? Colors.black : theme.colorScheme.primary)
        : (isEInk ? Colors.black : appleSecondaryLabelColor(context));
    return InkWell(
      borderRadius: BorderRadius.circular(isEInk ? 0 : 12),
      splashFactory: isEInk ? NoSplash.splashFactory : null,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
