import 'package:flutter/material.dart' show Theme;

import 'package:flutter/widgets.dart';

import 'widgets/controls.dart';
import 'widgets/line_icon.dart';
import 'widgets/paper_palette.dart';
import 'widgets/theme.dart';

/// Standalone developer-only visual check for the vector icon family.
class LineIconGallery extends StatefulWidget {
  const LineIconGallery({super.key});

  @override
  State<LineIconGallery> createState() => _LineIconGalleryState();
}

class _LineIconGalleryState extends State<LineIconGallery> {
  static const weights = [1.25, 1.75, 2.25, 2.75];
  static const sizes = [16.0, 20.0, 24.0, 32.0];
  double weight = 1.75;
  bool? dark;

  @override
  Widget build(BuildContext context) {
    final chinese = Localizations.maybeLocaleOf(context)?.languageCode == 'zh';
    final isDark = dark ?? Theme.of(context).brightness == Brightness.dark;
    return AnxTheme(
      display: Display.soft,
      motion: false,
      dark: isDark,
      child: Builder(
        builder: (context) {
          final s = paperPreviewColors(
            dark: isDark,
            highContrast: MediaQuery.highContrastOf(context),
          );
          Widget option(
            String label,
            bool selected,
            VoidCallback onTap, {
            Key? key,
            bool toggle = false,
          }) => AnxPress(
            key: key,
            label: label,
            selected: toggle ? null : selected,
            toggled: toggle ? selected : null,
            radius: 9,
            onTap: onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? s.primaryContainer : s.surfaceContainerLow,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: s.outlineVariant),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected ? s.onPrimaryContainer : s.onSurface,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          return SizedBox.expand(
            child: ColoredBox(
              color: s.surface,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chinese ? '线条与笔重' : 'Line icons',
                          style: TextStyle(
                            color: s.onSurface,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          chinese
                              ? '20 个矢量符号 · 16 / 20 / 24 / 32'
                              : '20 symbols · 16 / 20 / 24 / 32',
                          style: TextStyle(
                            color: s.onSurfaceVariant,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 19),
                        Text(
                          chinese ? '线宽' : 'Stroke',
                          style: TextStyle(
                            color: s.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final value in weights)
                              option(
                                value.toString(),
                                weight == value,
                                () => setState(() => weight = value),
                                key: ValueKey('stroke-$value'),
                              ),
                            option(
                              chinese ? '深色' : 'Dark',
                              isDark,
                              () => setState(() => dark = !isDark),
                              toggle: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 23),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final space = constraints.maxWidth;
                            final columns = (space / 142).floor().clamp(1, 6);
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
                                        color: s.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: s.outlineVariant,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          7,
                                          12,
                                          7,
                                          10,
                                        ),
                                        child: Column(
                                          children: [
                                            Wrap(
                                              spacing: 4,
                                              runSpacing: 5,
                                              alignment: WrapAlignment.center,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                for (final size in sizes)
                                                  AnxLineIcon(
                                                    glyph,
                                                    size: size,
                                                    strokeWidth: weight,
                                                    color: s.onSurface,
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              glyph.name,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: s.onSurfaceVariant,
                                                fontSize: 13,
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
        },
      ),
    );
  }
}
