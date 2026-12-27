# Liquid Glass Widgets source subset

These files come from the [liquid_glass_widgets 1.33.0 release](https://pub.dev/packages/liquid_glass_widgets/versions/1.33.0) by Sebastian Degenaar. The [MIT license and upstream renderer notice](../../../../assets/licenses/liquid_glass_widgets.txt) ship in the component package's assets.

| Original file | Anx integration |
| --- | --- |
| `lib/utils/indicator_jelly.dart` | Reads reduced motion from AnxTheme and MediaQuery. The original spring parameters, drag oscillator and shape calculations are preserved. |
| `lib/utils/indicator_lens.dart` | Unchanged optical settings. |
| `lib/src/widgets/surfaces/lens_content_warp.dart` | Accepts the compiled program from the Anx loader, which checks both passes before enabling the lens. Menu hooks and the package loader were removed. |
| `lib/src/widgets/shared/lens_inner_shadow_painter.dart` | Clamps the radius locally without the upstream theme constants. |
| `lib/src/engine/shader_image_filter.dart` | Unchanged Flutter version compatibility helper. |
| `shaders/lens_content_warp.frag`, `shaders/gles_compat.glsl` | Unchanged in the component package's shaders directory. |
| `shaders/liquid_glass_render.frag` | The native lens backdrop, edge clamping and spectral sampling functions are extracted in `shaders/lens_backdrop.frag`. Flutter provides the clipped shape and live background in physical view coordinates. |

Anx owns the track, hit targets, tab actions and platform fallback. The selection layer follows the high quality masking approach in `tab_bar_bottom_internal.dart`. It paints a magnified copy of each glyph inside the lens without registering a second button. The spring timings and horizontal drift in Anx follow the bottom bar and `tab_bar_drag_gesture_mixin.dart`. No native plugin or upstream navigation widget is bundled.

Run `flutter test --enable-impeller test/liquid_controls_test.dart` in the component package after updating these files. Also run `flutter test --enable-impeller test/widgets/reader_component_integration_test.dart` in the host to check packaged shader paths.
