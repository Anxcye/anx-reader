import 'package:flutter/material.dart';

import 'settings_preview_strings.dart';
import 'widgets/line_icon.dart';

/// A standalone design preview; never reads or updates the user's settings,
/// books or services. The only state lives for the lifetime of this route.
class AnxSettingsPreview extends StatefulWidget {
  const AnxSettingsPreview({super.key, this.initiallyDark, this.ink = false});

  final bool? initiallyDark;
  final bool ink;

  @override
  State<AnxSettingsPreview> createState() => _AnxSettingsPreviewState();
}

const _chapters = <(String, AnxGlyph)>[
  ('appearance', AnxGlyph.sliders),
  ('reading', AnxGlyph.book),
  ('library', AnxGlyph.shelf),
  ('sync', AnxGlyph.refresh),
  ('about', AnxGlyph.settings),
];

class _AnxSettingsPreviewState extends State<AnxSettingsPreview> {
  late bool _paper = widget.ink;
  ThemeMode _theme = ThemeMode.system;
  String _turn = 'slide';
  bool _titles = true;
  bool _sync = false;
  int _textSize = 17;
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final dark =
        !_paper &&
        (_theme == ThemeMode.dark ||
            (_theme == ThemeMode.system &&
                (widget.initiallyDark ??
                    Theme.of(context).brightness == Brightness.dark)));
    final contrast = _paper || MediaQuery.highContrastOf(context);
    final base = ColorScheme.fromSeed(
      seedColor: _paper ? Colors.grey : const Color(0xff426551),
      brightness: dark ? Brightness.dark : Brightness.light,
      contrastLevel: contrast ? 1 : 0,
    );
    final scheme = base.copyWith(
      surface: _paper
          ? Colors.white
          : dark
          ? const Color(0xff151916)
          : const Color(0xfff4f2ea),
      surfaceContainerLow: _paper
          ? Colors.white
          : dark
          ? const Color(0xff1d231e)
          : const Color(0xfffbf9f1),
      onSurface: _paper ? Colors.black : null,
      onSurfaceVariant: _paper ? Colors.black : null,
      primary: _paper ? Colors.black : null,
      onPrimary: _paper ? Colors.white : null,
      primaryContainer: _paper ? const Color(0xffe8e8e8) : null,
      onPrimaryContainer: _paper ? Colors.black : null,
      outlineVariant: _paper ? Colors.black : null,
    );
    return Theme(
      data: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        splashFactory: _paper || MediaQuery.disableAnimationsOf(context)
            ? NoSplash.splashFactory
            : null,
      ),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    String s(String key) => settingsPreviewCopy(context, key);
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        scrolledUnderElevation: 0,
        toolbarHeight: scale > 1.35 ? 72 : 56,
        title: Text(s('preview'), style: theme.textTheme.labelLarge),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= (scale > 1.45 ? 1000 : 800);
            final insets = EdgeInsetsDirectional.fromSTEB(
              wide ? 30 : 16,
              24,
              wide ? 30 : 16,
              32,
            );
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: scale > 1.45 ? 285 : 235,
                            child: ListView(
                              padding: insets,
                              children: [
                                _heading(context, s('settings'), s('safe')),
                                const SizedBox(height: 24),
                                for (final (i, chapter) in _chapters.indexed)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: ListTile(
                                      selected: _selected == i,
                                      selectedTileColor:
                                          theme.colorScheme.primaryContainer,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      minTileHeight: 52,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                      leading: AnxLineIcon(chapter.$2),
                                      title: Text(s(chapter.$1)),
                                      onTap: () =>
                                          setState(() => _selected = i),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          VerticalDivider(
                            width: 1,
                            color: theme.colorScheme.outlineVariant,
                          ),
                          Expanded(
                            child: ListView(
                              key: ValueKey('settings-detail-$_selected'),
                              padding: insets,
                              children: [_section(context, _selected)],
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: insets,
                        children: [
                          _heading(context, s('settings'), s('safe')),
                          const SizedBox(height: 28),
                          for (var i = 0; i < _chapters.length; i++) ...[
                            _section(context, i),
                            if (i < _chapters.length - 1)
                              const SizedBox(height: 28),
                          ],
                        ],
                      ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _heading(
    BuildContext context,
    String title,
    String description, {
    bool big = true,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style:
                (big
                        ? theme.textTheme.headlineMedium
                        : theme.textTheme.titleLarge)
                    ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _section(BuildContext context, int i) {
    String s(String key) => settingsPreviewCopy(context, key);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final chapter = _chapters[i].$1;
    final widgets = switch (chapter) {
      'appearance' => [
        _choice(
          context,
          s('theme'),
          s(_theme.name),
          AnxGlyph.sliders,
          ThemeMode.values,
          _theme,
          (v) => s(v.name),
          (v) => setState(() => _theme = v),
        ),
        SwitchListTile(
          title: Text(s('paper')),
          subtitle: Text(s('paperHint')),
          value: _paper,
          onChanged: (v) => setState(() => _paper = v),
        ),
      ],
      'reading' => [
        _choice(
          context,
          s('turn'),
          s(_turn),
          AnxGlyph.book,
          const ['slide', 'cover', 'scroll', 'curl'],
          _turn,
          s,
          (v) => setState(() => _turn = v),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 13, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s('type'), style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  IconButton.outlined(
                    tooltip: s('smaller'),
                    onPressed: _textSize > 13
                        ? () => setState(() => _textSize--)
                        : null,
                    icon: const AnxLineIcon(AnxGlyph.remove),
                  ),
                  Text('$_textSize', style: theme.textTheme.titleMedium),
                  IconButton.outlined(
                    tooltip: s('larger'),
                    onPressed: _textSize < 27
                        ? () => setState(() => _textSize++)
                        : null,
                    icon: const AnxLineIcon(AnxGlyph.add),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    s('sample'),
                    style: TextStyle(
                      fontSize: _textSize.toDouble(),
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      'library' => [
        SwitchListTile(
          title: Text(s('titles')),
          subtitle: Text(s('titlesHint')),
          value: _titles,
          onChanged: (v) => setState(() => _titles = v),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 16),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: AnxLineIcon(
                    AnxGlyph.book,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (_titles) Flexible(child: Text(s('sampleTitle'))),
            ],
          ),
        ),
      ],
      'sync' => [
        SwitchListTile(
          title: Text(s('webdav')),
          subtitle: Text(s('webdavHint')),
          value: _sync,
          onChanged: (v) => setState(() => _sync = v),
        ),
        ListTile(
          leading: const AnxLineIcon(AnxGlyph.download),
          title: Text(s('storage')),
          subtitle: Text(s('storageHint')),
        ),
      ],
      _ => [
        ListTile(
          leading: const AnxLineIcon(AnxGlyph.note),
          title: Text(s('license')),
          subtitle: Text(s('licenseHint')),
        ),
      ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, s(chapter), s('${chapter}Hint'), big: false),
        const SizedBox(height: 10),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, widget) in widgets.indexed) ...[
                if (index > 0) Divider(height: 1, color: colors.outlineVariant),
                widget,
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _choice<T>(
    BuildContext context,
    String title,
    String subtitle,
    AnxGlyph icon,
    List<T> choices,
    T value,
    String Function(T) label,
    ValueChanged<T> onChanged,
  ) => ListTile(
    minTileHeight: 60,
    leading: AnxLineIcon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const AnxLineIcon(AnxGlyph.forward, size: 18),
    onTap: () async {
      final chosen = await showDialog<T>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final item in choices)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, item),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(child: Text(label(item))),
                      if (item == value) const AnxLineIcon(AnxGlyph.check),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
      if (mounted && chosen != null) onChanged(chosen);
    },
  );
}
