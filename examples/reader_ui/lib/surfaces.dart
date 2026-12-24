import 'dart:ui' show ImageFilter;
import 'package:flutter/widgets.dart';
import 'anx_ui.dart';
import 'l10n/generated/strings.dart';
import 'widgets/theme.dart' show type, AnxMotion;

// An uneven set of chapter starts keeps the sample progress meaningful.
const _chapterStarts = [0, 7, 18, 27, 35, 51, 60, 68, 74, 79, 85, 91, 94, 98];
int _chapterIndex(int percent) =>
    _chapterStarts.lastIndexWhere((v) => v <= percent);

enum PanelStyle { flat, raised, inset }

class PreviewPanel extends StatelessWidget {
  const PreviewPanel({
    required this.child,
    this.border = 0,
    this.overlay = false,
    this.style = PanelStyle.raised,
    super.key,
  });
  final Widget child;
  final int border;
  final bool overlay;
  final PanelStyle style;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final raised = style == PanelStyle.raised;
    final inset = style == PanelStyle.inset;
    final glass = raised && s.liquid;
    final corner = overlay
        ? 30.0
        : raised
        ? 22.0
        : inset
        ? 16.0
        : 12.0;
    final radius = BorderRadius.circular(corner);
    final edge = s.ink
        ? s.text
        : border == 1
        ? s.accent
        : glass
        ? const Color(0xbfffffff)
        : s.track;
    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: glass
            ? null
            : inset
            ? s.wash
            : s.panel,
        gradient: glass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  s.panel.withValues(alpha: overlay ? .94 : .82),
                  s.panel.withValues(alpha: overlay ? .78 : .48),
                ],
              )
            : null,
        border: Border.all(
          color: edge,
          width: border == 1
              ? 2.6
              : s.ink
              ? 1.4
              : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(corner - 4),
            border: border == 2
                ? Border.all(color: s.ink ? s.text : s.accent)
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.all(overlay ? 15 : 11),
            child: child,
          ),
        ),
      ),
    );
    if (glass) {
      content = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: content,
      );
    }
    if (inset || (raised && s.ink)) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border(
            top: inset
                ? BorderSide(width: 3, color: s.ink ? s.text : s.track)
                : BorderSide.none,
            bottom: raised
                ? BorderSide(width: 3, color: s.text)
                : BorderSide.none,
          ),
        ),
        child: content,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: s.ink || !raised
            ? null
            : [
                BoxShadow(
                  color: const Color(
                    0xff111532,
                  ).withValues(alpha: overlay ? .16 : .08),
                  offset: const Offset(0, 6),
                  blurRadius: overlay ? 30 : 16,
                ),
              ],
      ),
      child: ClipRRect(borderRadius: radius, child: content),
    );
  }
}

List<Widget> surfaceExamples(
  Strings l, {
  required int border,
  required PanelStyle style,
  required ValueChanged<PanelStyle> onStyle,
  required ValueChanged<int> onBorder,
  required int percent,
  required ValueChanged<int> onProgress,
  required bool bookmarked,
  required VoidCallback onBookmark,
}) {
  final chapter = _chapterIndex(percent);
  final titles = l.chapterNames.split(',');
  assert(titles.length == _chapterStarts.length);
  Widget launcher(bool sheet) => Builder(
    builder: (context) => SizedBox(
      width: 176,
      child: AnxButton(
        label: sheet ? l.sheet : l.dialog,
        glyph: sheet ? AnxGlyph.expand : AnxGlyph.message,
        style: sheet ? AnxButtonStyle.filled : AnxButtonStyle.secondary,
        onTap: () async {
          final result = await _present(context, l, sheet, percent);
          if (result != null) onProgress(result);
        },
      ),
    ),
  );
  return [
    Builder(
      builder: (context) {
        final s = AnxTheme.of(context);
        final labels = [l.thin, l.bold, l.doubleLine];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final (i, name) in labels.indexed)
                AnxPress(
                  label: name,
                  selected: i == border,
                  onTap: () => onBorder(i),
                  child: SizedBox(
                    width: 60,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 54,
                          height: 43,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: i == border ? s.accent : s.panel,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: i == border ? s.accent : s.text,
                              width: i == 1 ? 2.6 : 1,
                            ),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: i == 2
                                  ? Border.all(
                                      color: i == border ? s.onAccent : s.text,
                                    )
                                  : null,
                            ),
                            child: i == border
                                ? AnxLineIcon(
                                    AnxGlyph.check,
                                    color: s.onAccent,
                                    size: 19,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(name, style: type(13, color: s.text)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: AnxSegments(
        options: [
          for (final title in [l.flat, l.raised, l.inset])
            (label: title, child: Text(title)),
        ],
        selected: style.index,
        onChanged: (i) => onStyle(PanelStyle.values[i]),
      ),
    ),
    Builder(
      builder: (context) {
        final s = AnxTheme.of(context);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: PreviewPanel(
            border: border,
            style: style,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          l.progress,
                          style: type(13, color: s.secondary),
                        ),
                      ),
                    ),
                    AnxPress(
                      label: l.bookmark,
                      selected: bookmarked,
                      onTap: onBookmark,
                      child: SizedBox.square(
                        dimension: 42,
                        child: AnxLineIcon(
                          bookmarked ? AnxGlyph.done : AnxGlyph.bookmark,
                          size: 20,
                          color: bookmarked ? s.accent : s.text,
                        ),
                      ),
                    ),
                  ],
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${(chapter + 1).toString().padLeft(2, "0")} · ${titles[chapter]}',
                    style: type(21, color: s.text, weight: 700),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 7,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: s.ink ? s.panel : s.track,
                          borderRadius: BorderRadius.circular(6),
                          border: s.ink ? Border.all(color: s.text) : null,
                        ),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: percent / 100,
                          child: ColoredBox(color: s.accent),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '$percent%',
                      style: type(13, color: s.text, weight: 650),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    ),
    launcher(true),
    launcher(false),
  ];
}

Future<int?> showProgressEditor(
  BuildContext context,
  int value, {
  String? title,
}) => _present(context, Strings.of(context), true, value, title: title);

Future<int?> _present(
  BuildContext context,
  Strings l,
  bool sheet,
  int initial, {
  String? title,
}) {
  final s = AnxTheme.of(context);
  final locale = Localizations.localeOf(context);
  return showGeneralDialog<int>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: l.close,
    barrierColor: sheet || s.ink
        ? const Color(0x00000000)
        : const Color(0x55101628),
    transitionDuration: s.motion
        ? sheet
              ? AnxMotion.enter
              : const Duration(milliseconds: 200)
        : Duration.zero,
    transitionBuilder: (_, animation, _, child) {
      if (sheet) {
        return AnxTheme(
          display: s.display,
          dark: s.dark,
          motion: s.motion,
          child: AnxSheetLayer(
            animation: animation,
            dismissLabel: l.close,
            onDismiss: () => Navigator.of(context).pop(),
            child: child,
          ),
        );
      }
      if (!s.motion) return child;
      final progress = animation.drive(CurveTween(curve: AnxMotion.settle));
      return FadeTransition(
        opacity: progress,
        child: ScaleTransition(
          scale: Tween(begin: .94, end: 1.0).animate(progress),
          child: child,
        ),
      );
    },
    pageBuilder: (context, _, _) {
      void close([int? value]) => Navigator.of(context).pop(value);
      return Localizations.override(
        context: context,
        locale: locale,
        delegates: const [Strings.delegate],
        child: AnxTheme(
          display: s.display,
          dark: s.dark,
          motion: s.motion,
          child: SafeArea(
            minimum: EdgeInsets.all(sheet ? 10 : 22),
            child: Align(
              alignment: sheet ? Alignment.bottomCenter : Alignment.center,
              heightFactor: sheet ? 1 : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: sheet ? 520 : 354),
                child: sheet
                    ? _ProgressSheet(initial: initial, title: title)
                    : SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        child: PreviewPanel(
                          overlay: true,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 6),
                              AnxLineIcon(
                                AnxGlyph.refresh,
                                size: 30,
                                color: s.accent,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                l.question,
                                textAlign: TextAlign.center,
                                style: type(20, weight: 700, color: s.text),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                l.detail,
                                textAlign: TextAlign.center,
                                style: type(14, color: s.secondary),
                              ),
                              const SizedBox(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: AnxButton(
                                      label: l.cancel,
                                      style: AnxButtonStyle.secondary,
                                      onTap: close,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AnxButton(
                                      label: l.clearProgress,
                                      onTap: () => close(0),
                                    ),
                                  ),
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
  );
}

class _ProgressSheet extends StatefulWidget {
  const _ProgressSheet({required this.initial, this.title});
  final String? title;
  final int initial;
  @override
  State<_ProgressSheet> createState() => _ProgressSheetState();
}

class _ProgressSheetState extends State<_ProgressSheet> {
  late int draft = widget.initial;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final chapters = l.chapterNames.split(',');
    void close([int? result]) => Navigator.of(context).pop(result);
    return LayoutBuilder(
      builder: (context, box) {
        final height = (322 / box.maxHeight).clamp(.46, .80);
        return AnxSnapSheet(
          initialHeight: height,
          expandLabel: l.expandSheet,
          collapseLabel: l.collapseSheet,
          onDismiss: close,
          header: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                AnxPress(
                  label: l.close,
                  onTap: close,
                  radius: 24,
                  child: SizedBox.square(
                    dimension: 46,
                    child: Center(
                      child: AnxLineIcon(
                        AnxGlyph.close,
                        size: 24,
                        color: s.text,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.title ?? l.adjust,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type(18, weight: 700, color: s.text),
                  ),
                ),
                AnxPress(
                  label: l.confirm,
                  onTap: () => close(draft),
                  radius: 24,
                  child: Container(
                    height: 44,
                    width: 70,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.accent,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        l.confirm,
                        style: type(15, color: s.onAccent, weight: 650),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          children: [
            const SizedBox(height: 10),
            Center(
              child: Text(
                '$draft%',
                style: type(38, color: s.accent, weight: 700, spacing: -1.2),
              ),
            ),
            AnxSlider(
              label: l.progress,
              value: draft,
              divisions: 100,
              format: (v) => '$v%',
              onChanged: (v) => setState(() => draft = v),
            ),
            const SizedBox(height: 12),
            Container(color: s.line, height: 1),
            const SizedBox(height: 16),
            Text(l.toc, style: type(15, color: s.secondary, weight: 650)),
            const SizedBox(height: 8),
            for (final (i, title) in chapters.indexed)
              Builder(
                builder: (context) {
                  final value = _chapterStarts[i];
                  final active = i == _chapterIndex(draft);
                  return AnxPress(
                    label: title,
                    selected: active,
                    onTap: () => setState(() => draft = value),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 54),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: active ? s.accent : null,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 38,
                            child: Text(
                              (i + 1).toString().padLeft(2, '0'),
                              style: type(
                                13,
                                color: active ? s.onAccent : s.secondary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              title,
                              style: type(
                                16,
                                color: active ? s.onAccent : s.text,
                              ),
                            ),
                          ),
                          if (active)
                            AnxLineIcon(
                              AnxGlyph.check,
                              size: 18,
                              color: s.onAccent,
                            )
                          else
                            Text(
                              '$value%',
                              style: type(13, color: s.secondary),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
