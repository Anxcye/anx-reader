import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/widgets.dart';
import '../anx_ui.dart';
import '../home_layouts.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type;
import 'design.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.show, super.key});
  final ValueChanged<PreviewSheet> show;

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    Widget row(AnxGlyph icon, String title, PreviewSheet sheet) => AnxPress(
      label: title,
      onTap: () => show(sheet),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: d.margin, vertical: 17),
        child: Row(
          children: [
            AnxLineIcon(icon, color: s.accent, size: 23),
            const SizedBox(width: 17),
            Expanded(
              child: Text(title, style: type(16, color: s.text, weight: 570)),
            ),
            AnxLineIcon(AnxGlyph.right, size: 19, color: s.secondary),
          ],
        ),
      ),
    );

    return SettingsBody(
      primary: s.accent,
      wordmarkStyle: type(130, color: s.accent, weight: 770, spacing: -6),
      divider: Container(
        height: 1,
        color: s.line,
        margin: EdgeInsets.symmetric(horizontal: d.margin, vertical: 6),
      ),
      themeMode: choices(
        [l.system, l.dark, l.light],
        d.followSystem
            ? 0
            : d.dark
            ? 1
            : 2,
        (i) => d.change(() {
          d.ink = false;
          d.followSystem = i == 0;
          d.dark = d.followSystem
              ? MediaQuery.platformBrightnessOf(context) == Brightness.dark
              : i == 1;
        }),
      ),
      webdav: Padding(
        padding: EdgeInsets.symmetric(horizontal: d.margin - 8, vertical: 4),
        child: Row(
          children: [
            AnxLineIcon(AnxGlyph.refresh, color: s.accent, size: 23),
            const SizedBox(width: 17),
            Expanded(
              child: Text(
                l.webDav,
                style: type(16, color: s.text, weight: 570),
              ),
            ),
            AnxSwitch(
              label: l.webDav,
              compact: true,
              value: d.sync,
              onChanged: (value) {
                d.change(() => d.sync = value);
                AnxToaster.of(context).show(
                  '${l.webDav} · ${value ? l.previewToggleOn : l.previewToggleOff}',
                  id: 'webdav',
                  icon: AnxGlyph.cloud,
                  undo: () => d.change(() => d.sync = !value),
                );
              },
            ),
          ],
        ),
      ),
      more: row(AnxGlyph.settings, l.moreSettings, PreviewSheet.more),
      about: row(AnxGlyph.info, l.previewAbout, PreviewSheet.about),
    );
  }
}

class MorePreferences extends StatelessWidget {
  const MorePreferences({super.key});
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
                trailing: AnxNumber(
                  d.fontSize,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _ModePicker(),
        const SizedBox(height: 12),
        toggle(
          AnxGlyph.animation,
          l.motion,
          s.motion,
          s.ink || MediaQuery.disableAnimationsOf(context)
              ? null
              : (v) => d.change(() => d.motion = v),
        ),
        toggle(
          AnxGlyph.headphones,
          l.narration,
          d.narration,
          (v) => d.change(() => d.narration = v),
        ),
        toggle(
          AnxGlyph.spark,
          l.assistant,
          d.assistant,
          (v) => d.change(() => d.assistant = v),
        ),
        SizedBox(height: d.gap),
        options,
        SizedBox(height: d.gap),
        Text(l.tryDesign, style: type(12, color: s.secondary)),
      ],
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
        d.followSystem = false;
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
