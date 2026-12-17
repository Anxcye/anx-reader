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

          return AlertDialog(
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
                    pickerAreaHeightPercent: 0.65,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.annotationColorPresetsLabel,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: presets.map((hex) {
                      final isSelected = hex == currentHex;
                      final canRemove = presets.length > 1;
                      return InputChip(
                        avatar: Icon(
                          Icons.circle,
                          size: 18,
                          color: annotationHexToColor(hex, alpha: 0xCC),
                        ),
                        label: Text(
                          '#$hex',
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: isSelected,
                        onPressed: () {
                          setStateDialog(() {
                            pickedColor = annotationHexToColor(hex);
                          });
                        },
                        onDeleted: canRemove
                            ? () {
                                Prefs().removeAnnotationColor(hex);
                                onPresetsChanged?.call();
                                setStateDialog(() {});
                              }
                            : null,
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
