import 'package:flutter/widgets.dart';

import '../anx_ui.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type;

enum ReaderPage { shelf, statistics, settings, controls }

enum PreviewSheet { book, design, tags, more, about, importBook }

/// This state belongs to a single preview route. No storage or services.
class PreviewData extends ChangeNotifier {
  PreviewData(
    this.original, {
    required this.ink,
    required this.dark,
    required this.initialRadius,
  }) : radius = initialRadius,
       seed = original;
  final Color original;
  final int initialRadius;
  StudyStyle? study;
  bool customSeed = false, customRadius = false;
  void selectStyle(StudyStyle next) {
    if (study == next) return;
    if (!customSeed) seed = next.seed;
    if (!customRadius) radius = next.radius;
    study = next;
  }

  Color seed;
  bool ink, dark;
  bool motion = true, authors = true, progress = true, grid = true;
  int radius, density = 1, fontSize = 18, goal = 45;
  bool sync = false, narration = true, assistant = true;
  bool followSystem = true, ascending = false;
  int sort = 2;
  final tags = <int>{};
  final library = <int>[0, 1, 2, 3, 4, 5, 6, 7, 8];
  final readOrder = <int>[0, 1, 2, 4, 8, 3, 6, 5, 7];
  final readings = [64, 35, 8, 100, 23, 0, 100, 0, 54, 0, 0, 0];
  final saved = <int>{1, 3, 8};

  double get gap =>
      [10.0, 15.0, 20.0][density] + (study == StudyStyle.paper ? 6 : 0);
  double get margin =>
      [14.0, 20.0, 26.0][density] + (study == StudyStyle.paper ? 4 : 0);

  void change(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void resetStyle() => change(() {
    customSeed = customRadius = false;
    seed = study?.seed ?? original;
    radius = study?.radius ?? initialRadius;
    density = 1;
  });
}

class PageScope extends InheritedNotifier<PreviewData> {
  const PageScope({required PreviewData data, required super.child, super.key})
    : super(notifier: data);

  static PreviewData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageScope>()!.notifier!;
}

class PagePanel extends StatelessWidget {
  const PagePanel({
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color,
    super.key,
  });
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    if (s.study != null && !s.luminous) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          border: s.paper || s.ink
              ? Border(
                  top: BorderSide(
                    color: s.ink ? s.text : s.text.withValues(alpha: .23),
                    width: s.ink ? 1 : .65,
                  ),
                )
              : null,
        ),
        child: child,
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: s.luminous
            ? (color ?? s.panel).withValues(alpha: .58)
            : color ?? s.panel,
        borderRadius: s.corners(32),
        border: Border.all(
          color: s.luminous ? s.panel.withValues(alpha: .72) : s.line,
          width: s.ink ? 1.3 : .8,
        ),
      ),
      child: child,
    );
  }
}

class PageAction extends StatelessWidget {
  const PageAction(
    this.glyph,
    this.label,
    this.onTap, {
    this.active = false,
    super.key,
  });
  final AnxGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return AnxPress(
      label: label,
      onTap: onTap,
      radius: 22,
      child: SizedBox.square(
        dimension: 44,
        child: AnxLineIcon(
          glyph,
          color: onTap == null
              ? s.track
              : active
              ? s.accent
              : s.text,
          strokeWidth: active
              ? 2.2
              : s.study != null
              ? 1.55
              : 1.8,
          size: s.study != null ? 21 : 23,
        ),
      ),
    );
  }
}

class Subhead extends StatelessWidget {
  const Subhead(this.text, {this.trailing, super.key});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: type(17, weight: 700, color: s.text)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

Widget choices(List<String> labels, int value, ValueChanged<int> onChanged) =>
    AnxSegments(
      options: [
        for (final label in labels)
          (
            label: label,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Text(label),
            ),
          ),
      ],
      selected: value,
      onChanged: onChanged,
    );

String timeLabel(Strings l, int minutes) => [
  if (minutes >= 60) '${minutes ~/ 60} ${l.hour}',
  if (minutes % 60 != 0 || minutes == 0) '${minutes % 60} ${l.minute}',
].join(' ');

class ReadingBar extends StatelessWidget {
  const ReadingBar(this.fraction, {this.height = 5, super.key});
  final double fraction, height;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Container(
      height: height,
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: s.ink ? s.panel : s.accent.withValues(alpha: .16),
        borderRadius: s.corners(height),
        border: s.ink ? Border.all(color: s.text) : null,
      ),
      child: FractionallySizedBox(
        widthFactor: fraction.clamp(0, 1),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: s.accent,
            borderRadius: s.corners(height),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}
