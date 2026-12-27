import 'dart:math' as math;

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// The reader's chrome overlays the live book, but never overlays its own
/// controls. The panel can use only the space left by the app bar, the
/// independent bottom toolbar, safe areas and the keyboard.
class ReaderControlsOverlay extends StatelessWidget {
  const ReaderControlsOverlay({
    super.key,
    required this.appBar,
    required this.onDismiss,
    required this.onContents,
    required this.onNotes,
    required this.onProgress,
    required this.onStyle,
    required this.onNarrate,
    this.panel,
    this.panelOwnsScroll = false,
  });

  final PreferredSizeWidget appBar;
  final VoidCallback onDismiss,
      onContents,
      onNotes,
      onProgress,
      onStyle,
      onNarrate;
  final Widget? panel;
  final bool panelOwnsScroll;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ReaderComponentTheme.ensure(
        context,
        ui.AnxBackdropScope(
          canSample: false,
          child: LayoutBuilder(builder: (context, constraints) {
            final theme = ui.AnxTheme.of(context);
            final insets = MediaQuery.viewInsetsOf(context);
            final padding = MediaQuery.paddingOf(context);
            final keyboard = math.min(insets.bottom, constraints.maxHeight);
            final available = constraints.maxHeight - keyboard;
            // With a tall keyboard in a short window, prioritise the currently
            // active controls over the top book bar. Don't paint behind the keyboard.
            final showAppBar = available >=
                appBar.preferredSize.height +
                    padding.top +
                    padding.bottom +
                    104;
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('reader-chrome-dismiss'),
                    onTap: onDismiss,
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: (_) {},
                    onVerticalDragEnd: (_) {},
                    child: ColoredBox(color: Colors.black.withAlpha(30)),
                  ),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: keyboard),
                    child: Column(
                      children: [
                        if (showAppBar)
                          ColoredBox(color: theme.panel, child: appBar),
                        Expanded(
                          child: SafeArea(
                            bottom: false,
                            top: !showAppBar,
                            child: LayoutBuilder(
                              builder: (context, bounds) {
                                // Always leave some exposed book area for tapping
                                // outside, without sacrificing the toolbar on a
                                // particularly short screen.
                                final gap =
                                    math.min(24.0, bounds.maxHeight * .08);
                                if (bounds.maxHeight - gap <
                                    padding.bottom +
                                        kMinInteractiveDimension +
                                        1) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: EdgeInsets.only(top: gap),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 600),
                                      child: ui.AnxOverlaySurface(
                                        radius: BorderRadius.vertical(
                                          top: theme.corners(32).topLeft,
                                        ),
                                        child: Material(
                                          type: MaterialType.transparency,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {},
                                            excludeFromSemantics: true,
                                            child: SafeArea(
                                              top: false,
                                              left: false,
                                              right: false,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (panel != null)
                                                    Flexible(
                                                      child: ClipRect(
                                                        key: const ValueKey(
                                                            'reader-chrome-panel'),
                                                        child: panelOwnsScroll
                                                            ? panel!
                                                            : SingleChildScrollView(
                                                                key: ValueKey(panel
                                                                    .runtimeType),
                                                                primary: false,
                                                                child: panel!,
                                                              ),
                                                      ),
                                                    ),
                                                  if (panel != null)
                                                    const Divider(height: 1),
                                                  Row(
                                                    key: const ValueKey(
                                                        'reader-chrome-toolbar'),
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceAround,
                                                    children: [
                                                      _button(
                                                          ui.AnxGlyph.contents,
                                                          l10n.readingContents,
                                                          onContents),
                                                      _button(
                                                          ui.AnxGlyph.edit,
                                                          l10n.navBarNotes,
                                                          onNotes),
                                                      _button(
                                                          ui.AnxGlyph.usage,
                                                          l10n.readingPageReadingInfoBookProgress,
                                                          onProgress),
                                                      _button(
                                                          ui.AnxGlyph.palette,
                                                          l10n.readingPageStyle,
                                                          onStyle),
                                                      _button(
                                                          ui.AnxGlyph
                                                              .headphones,
                                                          l10n.ttsNarrator,
                                                          onNarrate),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
        ));
  }

  Widget _button(ui.AnxGlyph glyph, String label, VoidCallback onPressed) =>
      Flexible(
        child: IconButton(
          icon: ui.AnxLineIcon(glyph),
          tooltip: label,
          onPressed: onPressed,
        ),
      );
}
