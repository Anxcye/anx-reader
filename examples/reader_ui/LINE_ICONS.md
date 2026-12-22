# Anx line icons

The demo-only family uses original geometry written directly for this project
on a shared 24 × 24 grid. No Lucide, Material glyph, SVG asset, or third-party
paths are used by the line painter, and the painter introduces no dependency.
The rounded joins/caps and empty optical margins are shared across glyphs.

```dart
import 'package:anx_reader_ui/widgets/line_icon.dart';

IconButton(
  tooltip: localizedBookmarkLabel,
  onPressed: toggleBookmark,
  icon: const AnxLineIcon(AnxGlyph.bookmark, strokeWidth: 1.75),
);
```

Use an existing control's localized label; only supply `semanticLabel` to an
otherwise meaningful standalone icon. `size` and `color` default to
`IconTheme`. Width is measured on the 24-unit grid and scales with the icon;
1.25–2.25 units are suggested for 16–24 logical pixels. The visual defaults
don't change hit target sizes. Back and forward mirror in RTL; action and object
icons are physically unchanged. Only developer/preview code should adopt the
family until a production migration is separately requested.

## Gallery and migration

The gallery contains 60 symbols grouped by navigation, library, reading,
audio, editing and tools. The inspector draws the selected symbol at 16, 20,
24 and 32 logical pixels. The slider covers 1.00 to 3.00 in 0.05 steps.
The four weight presets and four size controls affect the gallery only.

[icon_catalog.dart](lib/icon_catalog.dart) maps 144 existing icon identifiers
to candidates, including Material, Eva, Bootstrap and OctIcons names. Search by
the localized label, a glyph key such as `book`, or a legacy name such as
`EvaIcons.book_open`. The mapping is for visual evaluation. Review the
original action and selected state before replacing an icon. Brand marks and
specialized symbols without a candidate remain in their original families.

When extending the family, keep the order of the localized `glyphNames` labels
in sync with `AnxGlyph`. Add the entry to one gallery group and to the
alias map. Run the icon raster and gallery tests to check padding at 16 px,
RTL behavior, weight and name lookup.
