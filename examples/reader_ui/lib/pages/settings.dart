import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/widgets.dart';
import '../anx_ui.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type;
import 'design.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.editStyle, super.key});
  final VoidCallback editStyle;
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);

    Widget toggle(
      AnxGlyph glyph,
      String label,
      bool value,
      ValueChanged<bool>? onChange,
    ) => Row(
      children: [
        AnxLineIcon(glyph, size: 20, color: s.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, style: type(15, weight: 560, color: s.text)),
        ),
        const SizedBox(width: 8),
        AnxSwitch(
          label: label,
          compact: true,
          value: value,
          onChanged: onChange,
        ),
      ],
    );
    final style = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnxPress(
          label: l.appearance,
          onTap: editStyle,
          radius: 32,
          child: PagePanel(
            color: s.tint(s.dark ? .12 : .075),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: s.accent,
                    borderRadius: s.corners(26, scale: .8),
                  ),
                  child: AnxLineIcon(
                    AnxGlyph.book,
                    size: 32,
                    color: s.onAccent,
                    strokeWidth: 1.7,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Anx Reader',
                        style: type(
                          22,
                          weight: 760,
                          color: s.text,
                          spacing: -.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${l.appearance}   ·   ${[l.compact, l.normal, l.airy][d.density]}   ·   ${d.radius} px',
                        style: type(13, color: s.secondary),
                      ),
                    ],
                  ),
                ),
                AnxLineIcon(AnxGlyph.right, color: s.accent, size: 20),
              ],
            ),
          ),
        ),
        SizedBox(height: d.gap),
        PagePanel(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Column(
            children: [
              const _ModePicker(),
              const SizedBox(height: 10),
              AnxPress(
                label: l.themeSeed,
                onTap: editStyle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 49),
                  child: Row(
                    children: [
                      AnxLineIcon(AnxGlyph.palette, size: 20, color: s.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l.pageDesign,
                          style: type(15, weight: 560, color: s.text),
                        ),
                      ),
                      for (final color in [s.accent, s.tint(.6), s.tint(.23)])
                        Container(
                          width: 17,
                          height: 17,
                          margin: const EdgeInsetsDirectional.only(end: 4),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: s.ink ? Border.all(color: s.text) : null,
                          ),
                        ),
                      const SizedBox(width: 8),
                      AnxLineIcon(AnxGlyph.right, size: 17, color: s.secondary),
                    ],
                  ),
                ),
              ),
              Container(height: 1, color: s.line),
              toggle(
                AnxGlyph.animation,
                l.motion,
                s.motion,
                s.ink || MediaQuery.disableAnimationsOf(context)
                    ? null
                    : (v) => d.change(() => d.motion = v),
              ),
              if (s.ink || MediaQuery.disableAnimationsOf(context))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    s.ink ? l.ink : l.reduced,
                    style: type(13, color: s.secondary),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: d.gap),
        PagePanel(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Column(
            children: [
              toggle(
                AnxGlyph.cloud,
                l.webDav,
                d.sync,
                (v) => d.change(() => d.sync = v),
              ),
              Container(height: 1, color: s.line),
              toggle(
                AnxGlyph.spark,
                l.assistant,
                d.assistant,
                (v) => d.change(() => d.assistant = v),
              ),
              Container(height: 1, color: s.line),
              toggle(
                AnxGlyph.headphones,
                l.narration,
                d.narration,
                (v) => d.change(() => d.narration = v),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
          child: Text(l.tryDesign, style: type(12, color: s.secondary)),
        ),
      ],
    );
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PagePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.library, style: type(17, weight: 710, color: s.text)),
              const SizedBox(height: 12),
              choices(
                [l.viewGrid, l.viewList],
                d.grid ? 0 : 1,
                (i) => d.change(() => d.grid = i == 0),
              ),
              const SizedBox(height: 9),
              toggle(
                AnxGlyph.person,
                l.showAuthors,
                d.authors,
                (v) => d.change(() => d.authors = v),
              ),
              Container(height: 1, color: s.line),
              toggle(
                AnxGlyph.chart,
                l.showProgress,
                d.progress,
                (v) => d.change(() => d.progress = v),
              ),
            ],
          ),
        ),
        SizedBox(height: d.gap),
        PagePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.readingSample,
                style: type(17, weight: 710, color: s.text),
              ),
              const SizedBox(height: 14),
              Text(
                l.sampleSentence,
                style: type(d.fontSize.toDouble(), color: s.text, weight: 450),
              ),
              Subhead(
                l.fontSize,
                trailing: Text(
                  '${d.fontSize}',
                  style: type(15, color: s.accent),
                ),
              ),
              AnxSlider(
                label: l.fontSize,
                value: d.fontSize - 14,
                divisions: 14,
                format: (i) => '${i + 14}',
                onChanged: (v) => d.change(() => d.fontSize = 14 + v),
              ),
              Subhead(
                l.dailyGoal,
                trailing: Text(
                  timeLabel(l, d.goal),
                  style: type(14, color: s.accent),
                ),
              ),
              AnxSlider(
                label: l.dailyGoal,
                value: d.goal ~/ 5 - 1,
                divisions: 23,
                format: (i) => '${(i + 1) * 5}',
                onChanged: (v) => d.change(() => d.goal = (v + 1) * 5),
              ),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => ListView(
        padding: EdgeInsets.fromLTRB(d.margin, 2, d.margin, 24),
        children: box.maxWidth >= 720
            ? [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: style),
                    SizedBox(width: d.gap + 6),
                    Expanded(child: options),
                  ],
                ),
              ]
            : [style, SizedBox(height: d.gap), options],
      ),
    );
  }
}

class _ModePicker extends StatelessWidget {
  const _ModePicker();
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final d = PageScope.of(context);
    return choices(
      [l.light, l.dark, l.ink],
      d.ink
          ? 2
          : d.dark
          ? 1
          : 0,
      (i) => d.change(() {
        d.ink = i == 2;
        if (!d.ink) d.dark = i == 1;
      }),
    );
  }
}

class AppearanceEditor extends StatelessWidget {
  const AppearanceEditor({super.key});
  static const swatches = [
    Color(0xff147560),
    Color(0xff2764bf),
    Color(0xff7453b3),
    Color(0xffaa3d63),
    Color(0xffbd4c2c),
    Color(0xff97660b),
  ];

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final hex =
        '#${d.seed.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    final names = l.colorLabels.split(',');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _ModePicker(),
        if (!s.ink) ...[
          Subhead(
            l.themeSeed,
            trailing: Text(hex, style: type(13, weight: 600, color: s.accent)),
          ),
          LayoutBuilder(
            builder: (context, box) => Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 6,
              children: [
                for (final (i, color) in swatches.indexed)
                  AnxPress(
                    label: names[i],
                    selected: d.seed == color,
                    onTap: () => d.change(() => d.seed = color),
                    child: SizedBox(
                      width: box.maxWidth < 264 ? box.maxWidth / 3 - .1 : 44,
                      height: 44,
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 1.6,
                              color: d.seed == color
                                  ? s.accent
                                  : const Color(0x00000000),
                            ),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color,
                            ),
                            child: d.seed == color
                                ? const AnxLineIcon(
                                    AnxGlyph.check,
                                    size: 19,
                                    color: Color(0xffffffff),
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _HexColor(key: ValueKey(d.seed), initial: hex),
        ],
        Subhead(
          l.roundness,
          trailing: Text(
            '${d.radius} px',
            style: type(14, weight: 650, color: s.accent),
          ),
        ),
        Row(
          children: [
            AnimatedContainer(
              key: const ValueKey('corner-example'),
              duration: Duration(milliseconds: s.motion ? 110 : 0),
              height: 32,
              width: 40,
              decoration: BoxDecoration(
                color: s.wash,
                borderRadius: s.corners(16, scale: .5),
                border: Border.all(color: s.accent, width: 1.6),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: AnxSlider(
                label: l.roundness,
                value: d.radius,
                divisions: 32,
                format: (i) => '$i',
                onChanged: (i) => d.change(() => d.radius = i),
              ),
            ),
          ],
        ),
        Subhead(
          l.spacing,
          trailing: Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${l.margins} ${d.margin.round()}  ·  ${l.gutter} ${d.gap.round()}',
                style: type(12, color: s.secondary),
              ),
            ),
          ),
        ),
        choices(
          [l.compact, l.normal, l.airy],
          d.density,
          (i) => d.change(() => d.density = i),
        ),
        const SizedBox(height: 8),
        AnxPress(
          label: l.resetStyle,
          onTap: d.resetStyle,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnxLineIcon(AnxGlyph.restore, size: 17, color: s.accent),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    l.resetStyle,
                    style: type(14, weight: 620, color: s.accent),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HexColor extends StatefulWidget {
  const _HexColor({required this.initial, super.key});
  final String initial;
  @override
  State<_HexColor> createState() => _HexColorState();
}

class _HexColorState extends State<_HexColor> {
  late final input = TextEditingController(text: widget.initial);
  bool invalid = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final d = PageScope.of(context);
    void apply() {
      final hex = input.text.trim().replaceFirst(RegExp('^#'), '');
      if (!RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(hex)) {
        setState(() => invalid = true);
        return;
      }
      FocusScope.of(context).unfocus();
      setState(() => invalid = false);
      d.change(() => d.seed = Color(0xff000000 | int.parse(hex, radix: 16)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: CupertinoTextField(
                key: const ValueKey('theme-hex'),
                controller: input,
                prefix: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: d.seed,
                      border: Border.all(color: s.line),
                      borderRadius: s.corners(6, scale: .3),
                    ),
                  ),
                ),
                decoration: BoxDecoration(
                  color: s.canvas,
                  borderRadius: s.corners(20, scale: .78),
                  border: Border.all(color: invalid ? s.accent : s.line),
                ),
                style: type(15, color: s.text, weight: 560),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                placeholder: l.customColor,
                placeholderStyle: type(13, color: s.secondary),
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                onSubmitted: (_) => apply(),
                onChanged: (_) {
                  if (invalid) setState(() => invalid = false);
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                cursorColor: s.accent,
                cursorOpacityAnimates: s.motion,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: AnxButton(label: l.applyColor, onTap: apply),
            ),
          ],
        ),
        if (invalid) Text(l.hexHint, style: type(13, color: s.accent)),
      ],
    );
  }
}
