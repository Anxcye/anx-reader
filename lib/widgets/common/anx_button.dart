import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

enum AnxButtonType { filled, outlined, text }

class AnxButton extends StatelessWidget {
  const AnxButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.disabled = false,
    this.isLoading = false,
    this.type = AnxButtonType.filled,
    this.style,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.focusNode,
    this.autofocus = false,
    this.clipBehavior = Clip.none,
  })  : icon = null,
        label = null;

  const AnxButton.icon({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.disabled = false,
    this.isLoading = false,
    this.type = AnxButtonType.filled,
    this.style,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.focusNode,
    this.autofocus = false,
    this.clipBehavior = Clip.none,
  }) : child = null;

  const AnxButton.text({
    super.key,
    required this.onPressed,
    required this.child,
    this.disabled = false,
    this.isLoading = false,
    this.style,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.focusNode,
    this.autofocus = false,
    this.clipBehavior = Clip.none,
  })  : icon = null,
        label = null,
        type = AnxButtonType.text;

  const AnxButton.outlined({
    super.key,
    required this.onPressed,
    required this.child,
    this.disabled = false,
    this.isLoading = false,
    this.style,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.focusNode,
    this.autofocus = false,
    this.clipBehavior = Clip.none,
  })  : icon = null,
        label = null,
        type = AnxButtonType.outlined;

  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final Clip clipBehavior;
  final Widget? child;
  final Widget? icon;
  final Widget? label;
  final bool disabled;
  final bool isLoading;
  final AnxButtonType type;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? effectiveOnPressed =
        (disabled || isLoading) ? null : onPressed;
    final VoidCallback? effectiveOnLongPress =
        (disabled || isLoading) ? null : onLongPress;

    final text = child ?? label;
    if (type != AnxButtonType.text &&
        style == null &&
        !isLoading &&
        effectiveOnPressed != null &&
        onLongPress == null &&
        onHover == null &&
        onFocusChange == null &&
        focusNode == null &&
        !autofocus &&
        clipBehavior == Clip.none &&
        text is Text &&
        text.data != null &&
        text.style == null &&
        text.textAlign == null &&
        text.maxLines == null &&
        text.overflow == null &&
        text.semanticsLabel == null &&
        (icon == null ||
            icon is Icon &&
                (icon as Icon).color == null &&
                (icon as Icon).size == null)) {
      return ReaderComponentTheme.ensure(
        context,
        ui.AnxButton(
          label: text.data!,
          icon: (icon as Icon?)?.icon,
          onTap: effectiveOnPressed,
          style: type == AnxButtonType.filled
              ? ui.AnxButtonStyle.filled
              : ui.AnxButtonStyle.secondary,
        ),
      );
    }

    Widget buttonContent;

    if (isLoading) {
      buttonContent = SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2.0,
          color: type == AnxButtonType.filled
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).colorScheme.primary,
        ),
      );
      // When loading, if it's an icon button or has child, we essentially want to replace content with spinner
      // leveraging the button structure.
      // But for Icon buttons, `icon` param expects a Widget.
    } else {
      buttonContent = child ?? const SizedBox();
    }

    // Helper to build the specific button widget
    Widget buildButton({required Widget child}) {
      switch (type) {
        case AnxButtonType.filled:
          return FilledButton(
            onPressed: effectiveOnPressed,
            onLongPress: effectiveOnLongPress,
            onHover: onHover,
            onFocusChange: onFocusChange,
            style: style,
            focusNode: focusNode,
            autofocus: autofocus,
            clipBehavior: clipBehavior,
            child: child,
          );
        case AnxButtonType.outlined:
          return OutlinedButton(
            onPressed: effectiveOnPressed,
            onLongPress: effectiveOnLongPress,
            onHover: onHover,
            onFocusChange: onFocusChange,
            style: style,
            focusNode: focusNode,
            autofocus: autofocus,
            clipBehavior: clipBehavior,
            child: child,
          );
        case AnxButtonType.text:
          return TextButton(
            onPressed: effectiveOnPressed,
            onLongPress: effectiveOnLongPress,
            onHover: onHover,
            onFocusChange: onFocusChange,
            style: style,
            focusNode: focusNode,
            autofocus: autofocus,
            clipBehavior: clipBehavior,
            child: child,
          );
      }
    }

    // Handle Icon constructors
    if (icon != null && label != null) {
      Widget iconToUse = isLoading
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2.0,
                color: type == AnxButtonType.filled
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.primary,
              ),
            )
          : icon!;

      switch (type) {
        case AnxButtonType.filled:
          return FilledButton.icon(
            onPressed: effectiveOnPressed,
            onLongPress: effectiveOnLongPress,
            onHover: onHover,
            onFocusChange: onFocusChange,
            style: style,
            focusNode: focusNode,
            autofocus: autofocus,
            clipBehavior: clipBehavior,
            icon: iconToUse,
            label: label!,
          );
        case AnxButtonType.outlined:
          return OutlinedButton.icon(
            onPressed: effectiveOnPressed,
            onLongPress: effectiveOnLongPress,
            onHover: onHover,
            onFocusChange: onFocusChange,
            style: style,
            focusNode: focusNode,
            autofocus: autofocus,
            clipBehavior: clipBehavior,
            icon: iconToUse,
            label: label!,
          );
        case AnxButtonType.text:
          return TextButton.icon(
            onPressed: effectiveOnPressed,
            onLongPress: effectiveOnLongPress,
            onHover: onHover,
            onFocusChange: onFocusChange,
            style: style,
            focusNode: focusNode,
            autofocus: autofocus,
            clipBehavior: clipBehavior,
            icon: iconToUse,
            label: label!,
          );
      }
    }

    // Non-icon constructors
    if (isLoading) {
      return buildButton(
          child: SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
            strokeWidth: 2,
            color: type == AnxButtonType.filled
                ? Theme.of(context).colorScheme.onPrimary
                : Theme.of(context).colorScheme.primary),
      ));
    }

    return buildButton(child: buttonContent);
  }
}
