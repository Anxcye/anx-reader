import 'package:flutter/material.dart';

import 'widgets/line_icon.dart';

/// Standalone developer-only visual check for the vector icon family.
class LineIconGallery extends StatefulWidget {
  const LineIconGallery({super.key});

  @override
  State<LineIconGallery> createState() => _LineIconGalleryState();
}

class _LineIconGalleryState extends State<LineIconGallery> {
  static const weights = [1.25, 1.75, 2.25, 2.75];
  double weight = 1.75;
  bool? dark;

  @override
  Widget build(BuildContext context) {
    final chinese = Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
    final isDark = dark ?? Theme.of(context).brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xff485ccb),
      brightness: isDark ? Brightness.dark : Brightness.light,
    );
    final outerTheme = Theme.of(context);
    return Theme(
      data: outerTheme.copyWith(
        colorScheme: scheme,
        brightness: scheme.brightness,
      ),
      child: Material(
        color: scheme.surface,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chinese ? '线性图标' : 'Line icons',
                    style: outerTheme.textTheme.headlineSmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    chinese
                        ? '同一图形支持 16、20、24 与 32 像素'
                        : 'One geometry at 16, 20, 24 and 32 pixels',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        chinese ? '线宽' : 'Stroke',
                        style: TextStyle(color: scheme.onSurface),
                      ),
                      for (final value in weights)
                        ChoiceChip(
                          label: Text(value.toString()),
                          selected: weight == value,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => weight = value),
                          key: ValueKey('stroke-$value'),
                        ),
                      FilterChip(
                        label: Text(chinese ? '深色' : 'Dark'),
                        selected: isDark,
                        showCheckmark: false,
                        onSelected: (value) => setState(() => dark = value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final space = constraints.maxWidth;
                      final columns = (space / 155).floor().clamp(1, 6);
                      final width = (space - 8 * (columns - 1)) / columns;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final glyph in AnxGlyph.values)
                            SizedBox(
                              width: width,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: scheme.outlineVariant,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    children: [
                                      Wrap(
                                        spacing: 5,
                                        runSpacing: 4,
                                        alignment: WrapAlignment.center,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          for (final size in [
                                            16.0,
                                            20.0,
                                            24.0,
                                            32.0,
                                          ])
                                            AnxLineIcon(
                                              glyph,
                                              size: size,
                                              strokeWidth: weight,
                                              color: scheme.onSurface,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        glyph.name,
                                        style: TextStyle(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
