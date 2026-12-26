import 'package:flutter/widgets.dart';
import '../anx_ui.dart';
import '../home_layouts.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type;
import 'design.dart';
import 'study.dart';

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
        padding: EdgeInsets.symmetric(
          horizontal: s.study == null ? d.margin : 0,
          vertical: 17,
        ),
        child: Row(
          children: [
            AnxLineIcon(
              icon,
              color: s.study == null ? s.accent : s.text,
              size: s.study == null ? 23 : 21,
              strokeWidth: s.study == null ? 1.75 : 1.55,
            ),
            const SizedBox(width: 17),
            Expanded(
              child: Text(
                title,
                style: type(
                  16,
                  color: s.text,
                  weight: s.study == null ? 570 : 490,
                ),
              ),
            ),
            AnxLineIcon(AnxGlyph.right, size: 19, color: s.secondary),
          ],
        ),
      ),
    );

    final mode = d.followSystem
        ? 0
        : d.dark
        ? 1
        : 2;
    final modes = [l.system, l.dark, l.light];
    void setMode(int i) => d.change(() {
      d.ink = false;
      d.followSystem = i == 0;
      d.dark = d.followSystem
          ? MediaQuery.platformBrightnessOf(context) == Brightness.dark
          : i == 1;
    });
    final sync = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: s.study == null ? d.margin - 8 : 0,
        vertical: 4,
      ),
      child: Row(
        children: [
          AnxLineIcon(
            AnxGlyph.refresh,
            color: s.study == null ? s.accent : s.text,
            size: s.study == null ? 23 : 21,
            strokeWidth: s.study == null ? 1.75 : 1.55,
          ),
          const SizedBox(width: 17),
          Expanded(
            child: Text(
              l.webDav,
              style: type(
                16,
                color: s.text,
                weight: s.study == null ? 570 : 490,
              ),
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
    );
    final more = row(AnxGlyph.settings, l.moreSettings, PreviewSheet.more);
    final about = row(AnxGlyph.info, l.previewAbout, PreviewSheet.about);
    if (s.study != null) {
      return StudySettings(
        themeMode: choices(modes, mode, setMode),
        sync: sync,
        more: more,
        about: about,
        appearance: row(AnxGlyph.palette, l.pageDesign, PreviewSheet.design),
      );
    }
    return SettingsBody(
      primary: s.accent,
      wordmarkStyle: type(130, color: s.accent, weight: 770, spacing: -6),
      divider: Container(
        height: 1,
        color: s.line,
        margin: EdgeInsets.symmetric(horizontal: d.margin, vertical: 6),
      ),
      themeMode: choices(modes, mode, setMode),
      webdav: sync,
      more: more,
      about: about,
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
          AnxColorPicker(
            value: d.seed,
            names: names,
            hint: l.customColor,
            applyLabel: l.applyColor,
            errorLabel: l.hexHint,
            onChanged: (color) => d.change(() {
              d.seed = color;
              d.customSeed = true;
            }),
          ),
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
                onChanged: (i) => d.change(() {
                  d.radius = i;
                  d.customRadius = true;
                }),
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
