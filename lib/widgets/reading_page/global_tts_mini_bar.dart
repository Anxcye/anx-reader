import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/page/tts_immersive_page.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Compact global floating audiobook capsule rendered on HomePage/Bookshelf
/// when the user navigates out of ReadingPage with background TTS enabled.
class GlobalTtsMiniBar extends ConsumerWidget {
  const GlobalTtsMiniBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondary = appleSecondaryLabelColor(context);

    return ValueListenableBuilder<TtsSessionState>(
      valueListenable: TtsHandler().sessionNotifier,
      builder: (context, session, _) {
        final activeBook = TtsHandler().activeBook;
        if (!session.isActive || activeBook == null) {
          return const SizedBox.shrink();
        }

        final surface = isEInk ? Colors.white : tokens.bgSurface;
        final border = tokens.borderHairline;

        final subtitle = session.currentText.trim().isNotEmpty
            ? session.currentText.trim()
            : (session.chapterTitle.trim().isNotEmpty
                ? session.chapterTitle.trim()
                : L10n.of(context).readerTtsBackgroundListening);

        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            height: isEInk ? 58 : 56,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(isEInk ? 0 : 18),
              border: Border.all(
                color: border,
                width: tokens.borderWidth,
              ),
              boxShadow: isEInk
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.42 : 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TtsImmersivePage(book: activeBook),
                    ),
                  ),
                  child: BookCover(
                    book: activeBook,
                    width: 30,
                    height: 40,
                    radius: isEInk ? 0 : 4,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => pushToReadingPage(ref, context, activeBook),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeBook.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isEInk
                                ? Colors.black
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: secondary),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: session.isPlaying
                      ? L10n.of(context).readerTtsPause
                      : L10n.of(context).readerTtsContinue,
                  onPressed: () {
                    if (session.isPlaying) {
                      audioHandler.pause();
                    } else {
                      audioHandler.play();
                    }
                  },
                  icon: Icon(
                    session.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    size: 30,
                    color: tokens.accentPrimary,
                  ),
                ),
                IconButton(
                  tooltip: L10n.of(context).readerTtsCloseAudiobook,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => audioHandler.stop(),
                  icon: Icon(Icons.close_rounded, size: 19, color: secondary),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
