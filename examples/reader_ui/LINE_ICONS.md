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

| Use | Symbols |
| --- | --- |
| Navigation and toolbars | back, forward, search, close, more, contents |
| Shelf and reader | book, shelf, bookmark, note, headphones, tag, star |
| Settings and actions | settings, sliders, download, refresh, add, remove, check |

`LineIconGallery` shows several stroke weights and scales, independently of
the user's appearance preference. It is meant for a developer settings route.
