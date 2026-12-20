import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

class AnnotationColorPickerResult {
  final String hexColor;
  final bool saveAsPreset;

  const AnnotationColorPickerResult({
    required this.hexColor,
    this.saveAsPreset = false,
  });
}

/// Dedicated color picker dialog for text annotations.
/// Kept separate from `showRgbColorPicker` so the 1.14 tag color picker remains untouched.
Future<AnnotationColorPickerResult?> showAnnotationColorPickerDialog({
  required BuildContext context,
  required Color initialColor,
  VoidCallback? onPresetsChanged,
}) async {
  Color pickedColor = initialColor.withAlpha(0xFF);

  return showDialog<AnnotationColorPickerResult>(
    context: context,
    builder: (dialogContext) {
      final l10n = L10n.of(context);
      return StatefulBuilder(
        builder: (context, setStateDialog) {
          final presets = Prefs().annotationColors;
          final currentHex = colorToAnnotationHex(pickedColor);
          final isAlreadyPreset = presets.contains(currentHex);
          final colorScheme = Theme.of(context).colorScheme;

          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
            contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    l10n.annotationColorPaletteTitle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Prefs().resetAnnotationColors();
                    onPresetsChanged?.call();
                    setStateDialog(() {});
                    AnxToast.show(l10n.annotationColorResetSuccess);
                  },
                  child: Text(l10n.commonReset),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ColorPicker(
                    hexInputBar: true,
                    enableAlpha: false,
                    pickerColor: pickedColor,
                    onColorChanged: (Color color) {
                      setStateDialog(() {
                        pickedColor = color.withAlpha(0xFF);
                      });
                    },
                    pickerAreaHeightPercent: 0.45,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.annotationColorPresetsLabel,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: presets.map((hex) {
                      final isSelected = hex == currentHex;
                      final canRemove = presets.length > 1;
                      final swatchColor =
                          annotationHexToColor(hex, alpha: 0xFF);
                      final checkColor = swatchColor.computeLuminance() > 0.5
                          ? Colors.black87
                          : Colors.white;

                      return SizedBox(
                        width: 36,
                        height: 36,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                onTap: () {
                                  setStateDialog(() {
                                    pickedColor = swatchColor;
                                  });
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: swatchColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? colorScheme.onSurface
                                          : colorScheme.outlineVariant,
                                      width: isSelected ? 2.5 : 1,
                                    ),
                                  ),
                                  child: isSelected
                                      ? Icon(
                                          Icons.check,
                                          size: 18,
                                          color: checkColor,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            if (canRemove)
                              Positioned(
                                top: -4,
                                right: -4,
                                child: GestureDetector(
                                  onTap: () {
                                    Prefs().removeAnnotationColor(hex);
                                    onPresetsChanged?.call();
                                    setStateDialog(() {});
                                  },
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color:
                                          colorScheme.surfaceContainerHighest,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: colorScheme.outlineVariant,
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.close,
                                      size: 11,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.commonCancel),
              ),
              if (!isAlreadyPreset)
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(
                      AnnotationColorPickerResult(
                        hexColor: currentHex,
                        saveAsPreset: true,
                      ),
                    );
                  },
                  child: Text(l10n.annotationColorAddPreset),
                ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(
                    AnnotationColorPickerResult(
                      hexColor: currentHex,
                      saveAsPreset: false,
                    ),
                  );
                },
                child: Text(l10n.commonApply),
              ),
            ],
          );
        },
      );
    },
  );
}
