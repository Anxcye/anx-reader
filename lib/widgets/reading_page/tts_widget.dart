import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/page/settings_page/narrate.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/service/tts/tts_service.dart' as tts_svc;
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/more_settings.dart';
import 'package:anx_reader/widgets/reading_page/widget_title.dart';
import 'package:flutter/material.dart';
import 'package:iconsx_plus/iconsx_plus.dart';

class TtsWidget extends StatefulWidget {
  const TtsWidget({super.key, required this.epubPlayerKey});

  final GlobalKey<EpubPlayerState> epubPlayerKey;

  @override
  State<TtsWidget> createState() => _TtsWidgetState();
}

class _TtsWidgetState extends State<TtsWidget> {
  double volume = TtsHandler().volume;
  double pitch = TtsHandler().pitch;
  double rate = TtsHandler().rate;
  double stopSeconds = 0;
  Timer? stopTimer;

  @override
  void initState() {
    if (TtsHandler().ttsStateNotifier.value != TtsStateEnum.playing) {
      final state = widget.epubPlayerKey.currentState;
      if (state != null) {
        final bookContext = state.buildTtsBookContext();
        TtsHandler()
            .initForBook(
          book: bookContext,
          bridgeProvider: () => state.mounted ? state.readerBridge : null,
          chapterTitleProvider: () => state.mounted ? state.chapterTitle : '',
        )
            .then((_) {
          audioHandler.play();
        });
      }
    }

    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  String _getTtsServiceLabel(BuildContext context) {
    final serviceId = Prefs().ttsService;
    if (serviceId == 'system') {
      return L10n.of(context).ttsTypeSystem;
    }
    return tts_svc.getTtsService(serviceId).getLabel(context);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TtsStateEnum>(
      valueListenable: TtsHandler().ttsStateNotifier,
      builder: (context, ttsState, child) {
        Widget volume() {
          return Row(
            children: [
              Text(L10n.of(context).ttsVolume),
              Expanded(
                child: ReaderSlider(
                  value: TtsHandler().volume,
                  onChanged: (newVolume) {
                    setState(() {
                      TtsHandler().volume = newVolume;
                    });
                  },
                  min: 0.0,
                  max: 1.0,
                  divisions: 10,
                  label: L10n.of(context).ttsVolume,
                  format: (value) => value.toStringAsFixed(1),
                ),
              ),
            ],
          );
        }

        Widget pitch() {
          return Row(
            children: [
              Text(L10n.of(context).ttsPitch),
              Expanded(
                child: ReaderSlider(
                  value: TtsHandler().pitch,
                  onChanged: (newPitch) {
                    setState(() {
                      TtsHandler().pitch = newPitch;
                    });
                  },
                  min: 0.5,
                  max: 2.0,
                  divisions: 15,
                  label: L10n.of(context).ttsPitch,
                  format: (value) => value.toStringAsFixed(1),
                ),
              ),
            ],
          );
        }

        Widget rate() {
          return Row(
            children: [
              Text(L10n.of(context).ttsRate),
              Expanded(
                child: ReaderSlider(
                  value: TtsHandler().rate,
                  onChanged: (newRate) {
                    setState(() {
                      TtsHandler().rate = newRate;
                    });
                  },
                  min: 0.0,
                  max: 2.0,
                  divisions: 10,
                  label: L10n.of(context).ttsRate,
                  format: (value) => value.toStringAsFixed(1),
                ),
              ),
            ],
          );
        }

        Widget sliders() {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 5, 20, 0),
            child: Column(
              children: [
                volume(),
                pitch(),
                rate(),
                Row(
                  children: [
                    Expanded(child: Text(L10n.of(context).ttsType)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: GestureDetector(
                        onTap: () {
                          showReaderSheet<void>(
                            context: context,
                            initialHeight: .7,
                            fill: true,
                            builder: (context) => const NarrateSettings(),
                          ).then((_) {
                            if (mounted) setState(() {});
                          });
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _getTtsServiceLabel(context),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_ios,
                              size: 14,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        Widget buttons() {
          return SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              children: [
                IconButton(
                  onPressed: () {
                    TtsHandler().playPreviousSection();
                  },
                  icon: const Icon(EvaIcons.arrowhead_left),
                ),
                IconButton(
                  onPressed: () {
                    TtsHandler().playPrevious();
                  },
                  icon: const Icon(EvaIcons.chevron_left),
                ),
                IconButton(
                  onPressed: () {
                    ttsState == TtsStateEnum.playing
                        ? audioHandler.pause()
                        : audioHandler.play();
                  },
                  icon: ttsState == TtsStateEnum.playing
                      ? const Icon(EvaIcons.pause_circle_outline)
                      : const Icon(EvaIcons.play_circle_outline),
                ),
                IconButton(
                  onPressed: () {
                    audioHandler.stop();
                  },
                  icon: const Icon(EvaIcons.stop_circle_outline),
                ),
                IconButton(
                  onPressed: () {
                    TtsHandler().playNext();
                  },
                  icon: const Icon(EvaIcons.chevron_right),
                ),
                IconButton(
                  onPressed: () {
                    TtsHandler().playNextSection();
                  },
                  icon: const Icon(EvaIcons.arrowhead_right),
                ),
              ],
            ),
          );
        }

        Widget locateButton() {
          return ValueListenableBuilder<TtsSentenceUnit?>(
            valueListenable: TtsHandler().currentUnitNotifier,
            builder: (context, currentUnit, _) {
              final canLocate = currentUnit != null;
              return ValueListenableBuilder<bool>(
                valueListenable: TtsHandler().isFollowingNotifier,
                builder: (context, isFollowing, _) {
                  return TextButton.icon(
                    onPressed: canLocate
                        ? () {
                            TtsHandler().locateCurrentPosition();
                          }
                        : null,
                    icon: Icon(
                      isFollowing
                          ? Icons.my_location
                          : Icons.location_searching,
                      size: 18,
                    ),
                    label: Text(L10n.of(context).ttsLocate),
                  );
                },
              );
            },
          );
        }

        Widget stopTimerWidget() {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 5, 20, 0),
            child: Row(
              children: [
                const Icon(EvaIcons.clock_outline),
                const SizedBox(width: 10),
                Expanded(
                  child: ReaderSlider(
                    value: stopSeconds / 60,
                    onChanged: (newValue) {
                      setState(() {
                        stopSeconds = newValue * 60;
                        stopTimer?.cancel();

                        if (stopSeconds > 0) {
                          stopTimer = Timer.periodic(
                            const Duration(seconds: 5),
                            (timer) {
                              if (stopSeconds > 5) {
                                stopSeconds -= 5;
                                if (mounted) {
                                  setState(() {});
                                }
                                return;
                              } else {
                                TtsHandler().stop();
                                stopSeconds = 0;
                                timer.cancel();
                                if (mounted) {
                                  setState(() {});
                                }
                              }
                            },
                          );
                        }
                      });
                    },
                    min: 0.0,
                    max: 60.0,
                    label: L10n.of(context)
                        .ttsStopAfter((stopSeconds / 60).ceil()),
                    format: (v) =>
                        L10n.of(context).commonMinutesFull(v.round()),
                  ),
                ),
                Flexible(
                  child: Text(
                    L10n.of(context).ttsStopAfter((stopSeconds / 60).ceil()),
                  ),
                ),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Column(
            children: [
              widgetTitle(
                L10n.of(context).ttsNarrator,
                ReadingSettings.style,
              ),
              buttons(),
              locateButton(),
              const Divider(),
              stopTimerWidget(),
              sliders(),
            ],
          ),
        );
      },
    );
  }
}
