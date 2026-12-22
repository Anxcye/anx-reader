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

The developer preview has 164 symbols in 13 groups. The inspector draws a
selection at 16, 20, 24 and 32 logical pixels. Its stroke control ranges from
1.00 to 3.00 in 0.05 steps. The size and weight controls also apply to the
new drawings in the comparison view.

The three tabs serve different purposes.

- **Icons** shows every Anx drawing, including two controls introduced in the
  preview itself (the plain minus and shelf list).
- **Compare** pairs 251 existing font identifiers with proposed replacements.
  Search for a localized label, an Anx name, an identifier such as
  `EvaIcons.book_open` or a file such as `page/reading_page.dart`. Tap a row
  to see its source paths and select that drawing in the inspector.
- **Logos** preserves three font marks and ten PNGs. The host bundles those
  images. For a standalone web preview, run `flutter build web` followed by
  `dart tool/collect_icons.dart --check --web-assets` and serve `build/web`.
  Without staging the host assets the standalone preview shows PNG labels.

[The collector](tool/collect_icons.dart) scans explicit icon constants and
literal PNG paths in the host's handwritten Dart files under `lib/`. It skips
generated files and comments. Its scope excludes the WebView, native platform
controls, dynamically resolved images and book content. The inventory is for
design review. Check context and state before migrating a production control.

Run from `examples/reader_ui` after edits to the host.

```sh
dart tool/collect_icons.dart
dart tool/collect_icons.dart --check
flutter analyze
flutter test
```

Commit the refreshed [inventory](lib/icon_sources.dart) together with the
[mapping](lib/icon_catalog.dart). Assign each old identifier once, either to a
candidate or to the original marks. Keep the localized `glyphNames` in enum
order and `logoNames` in gallery order. The tests verify coverage, rendering at
16 px, RTL behavior, weight, search and navigation between tabs.
