import 'dart:ui' show ImageFilter;
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'anx_ui.dart';
import 'l10n/generated/strings.dart';
import 'widgets/theme.dart' show type;

class PreviewPanel extends StatelessWidget {
  const PreviewPanel({required this.child, this.border = 0, this.overlay = false, super.key});
  final Widget child;
  final int border;
  final bool overlay;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final radius = BorderRadius.circular(overlay ? 30 : 22);
    final edge = s.ink
        ? s.text
        : border == 1
        ? s.accent
        : s.liquid
        ? const Color(0xbfffffff)
        : s.track;
    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: s.liquid ? null : s.panel,
        gradient: s.liquid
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
            borderRadius: BorderRadius.circular(overlay ? 26 : 18),
            border: border == 2 ? Border.all(color: s.ink ? s.text : s.accent) : null,
          ),
          child: Padding(padding: EdgeInsets.all(overlay ? 15 : 11), child: child),
        ),
      ),
    );
    if (s.liquid) {
      content = BackdropFilter(filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16), child: content);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: s.ink
            ? null
            : [
                BoxShadow(
                  color: const Color(0xff111532).withValues(alpha: overlay ? .16 : .08),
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
  required ValueChanged<int> onBorder,
  required int percent,
  required ValueChanged<int> onProgress,
  required bool bookmarked,
  required VoidCallback onBookmark,
}) {
  Widget launcher(bool sheet) => Builder(
    builder: (context) => SizedBox(
      width: 176,
      child: AnxButton(
        label: sheet ? l.sheet : l.dialog,
        icon: sheet ? LucideIcons.panelBottom : LucideIcons.messageSquare,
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
                                  ? Border.all(color: i == border ? s.onAccent : s.text)
                                  : null,
                            ),
                            child: i == border
                                ? Icon(LucideIcons.check, color: s.onAccent, size: 19)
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
    Builder(
      builder: (context) {
        final s = AnxTheme.of(context);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: PreviewPanel(
            border: border,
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
                        child: Text(l.progress, style: type(13, color: s.secondary)),
                      ),
                    ),
                    AnxPress(
                      label: l.bookmark,
                      selected: bookmarked,
                      onTap: onBookmark,
                      child: SizedBox.square(
                        dimension: 42,
                        child: Icon(
                          bookmarked ? LucideIcons.bookmarkCheck : LucideIcons.bookmark,
                          size: 20,
                          color: bookmarked ? s.accent : s.text,
                        ),
                      ),
                    ),
                  ],
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(l.chapter, style: type(21, color: s.text, weight: 700)),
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
                    Text('$percent%', style: type(13, color: s.text, weight: 650)),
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

Future<int?> _present(BuildContext context, Strings l, bool sheet, int initial) {
  final s = AnxTheme.of(context);
  int draft = initial;
  double drag = 0;
  return showGeneralDialog<int>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: l.close,
    barrierColor: s.ink ? const Color(0x00000000) : const Color(0x55101628),
    transitionDuration: s.motion ? Duration(milliseconds: s.liquid ? 270 : 185) : Duration.zero,
    transitionBuilder: (_, animation, _, child) {
      if (!s.motion) return child;
      final progress = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return sheet
          ? SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(progress),
              child: child,
            )
          : FadeTransition(
              opacity: progress,
              child: ScaleTransition(
                scale: Tween(begin: .94, end: 1.0).animate(progress),
                child: child,
              ),
            );
    },
    pageBuilder: (context, _, _) {
      void close([int? value]) => Navigator.of(context).pop(value);
      return AnxTheme(
        display: s.display,
        dark: s.dark,
        motion: s.motion,
        child: SafeArea(
          minimum: EdgeInsets.all(sheet ? 12 : 22),
          child: Align(
            alignment: sheet ? Alignment.bottomCenter : Alignment.center,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: sheet ? 480 : 354),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: PreviewPanel(
                  overlay: true,
                  child: StatefulBuilder(
                    builder: (context, update) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (sheet) ...[
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) => drag = 0,
                            onVerticalDragUpdate: (e) => drag += e.delta.dy,
                            onVerticalDragEnd: (e) {
                              if (drag > 30 || (e.primaryVelocity ?? 0) > 400) close();
                            },
                            child: SizedBox(
                              height: 32,
                              width: double.infinity,
                              child: Center(
                                child: Container(
                                  width: 42,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: s.secondary,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(l.adjust, style: type(20, weight: 700, color: s.text)),
                              ),
                              AnxPress(
                                label: l.close,
                                onTap: close,
                                child: SizedBox.square(
                                  dimension: 44,
                                  child: Icon(LucideIcons.x, size: 20, color: s.text),
                                ),
                              ),
                            ],
                          ),
                          Text('$draft%', style: type(36, weight: 700, color: s.accent)),
                          AnxSlider(
                            label: l.progress,
                            value: draft,
                            divisions: 100,
                            format: (v) => '$v%',
                            onChanged: (v) => update(() => draft = v),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: AnxButton(label: l.confirm, onTap: () => close(draft)),
                          ),
                        ] else ...[
                          const SizedBox(height: 6),
                          Icon(LucideIcons.rotateCcw, size: 30, color: s.accent),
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
                                child: AnxButton(label: l.clearProgress, onTap: () => close(0)),
                              ),
                            ],
                          ),
                        ],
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
