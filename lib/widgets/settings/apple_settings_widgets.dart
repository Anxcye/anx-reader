import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Detects E-INK mode safely even in widget tests where [Prefs] may not be
/// initialized yet.
bool isSettingsEInkMode(BuildContext context) {
  try {
    if (Prefs().isEInkMode) return true;
  } catch (_) {}
  final scheme = Theme.of(context).colorScheme;
  return scheme.primary == Colors.black &&
      scheme.secondary == Colors.black &&
      scheme.surface == Colors.white;
}

/// Editorial grouped canvas color (`#F6F4EF` light, `#121417`/`#000000` dark,
/// pure `#FFFFFF` on E-INK).
Color appleGroupedBackgroundColor(BuildContext context) =>
    AnxEditorialTokens.of(context).bgCanvas;

/// Editorial inset grouped card fill color (`#FFFFFF` light, elevated dark card
/// on dark/OLED, pure `#FFFFFF` on E-INK).
Color appleGroupedCardColor(BuildContext context) =>
    AnxEditorialTokens.of(context).bgSurface;

/// Editorial subtle hairline divider color inside grouped cards.
Color appleGroupedDividerColor(BuildContext context) =>
    AnxEditorialTokens.of(context).borderHairline;

/// Editorial muted secondary label color for section headers, footers, and
/// trailing setting values.
Color appleSecondaryLabelColor(BuildContext context) {
  final tokens = AnxEditorialTokens.of(context);
  if (tokens.isEInk) return const Color(0xFF222222);
  return tokens.textSecondary;
}

/// Classic iOS Settings 28×28 colorful Squircle icon badge.
/// Automatically degrades to a crisp monochrome outline icon in E-INK mode.
class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 28,
    this.iconSize = 17,
  });

  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    if (isEInk) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icon(
            icon,
            size: 21,
            color: Colors.black,
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: iconSize,
        color: Colors.white,
      ),
    );
  }
}

/// Apple Settings-style rounded search field with instant clear button.
/// Degrades to a sharp black-bordered rectangle in E-INK mode.
class AppleSettingsSearchBar extends StatelessWidget {
  const AppleSettingsSearchBar({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String placeholder;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fillColor = isEInk
        ? Colors.white
        : isDark
            ? const Color(0xFF2C2C2E)
            : const Color(0xFFE5E5EA).withValues(alpha: 0.72);
    final fgColor = isEInk
        ? Colors.black
        : Theme.of(context).colorScheme.onSurface;
    final hintColor = isEInk
        ? const Color(0xFF333333)
        : appleSecondaryLabelColor(context);

    return Container(
      height: isEInk ? 46 : 40,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
        border: isEInk ? Border.all(color: Colors.black, width: 1.2) : null,
      ),
      child: TextField(
        key: const ValueKey('settings-search-input'),
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 15, color: fgColor),
        decoration: InputDecoration(
          hintText: placeholder,
          hintStyle: TextStyle(fontSize: 15, color: hintColor),
          prefixIcon: Icon(
            CupertinoIcons.search,
            size: 18,
            color: hintColor,
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 38,
            minHeight: 38,
          ),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  key: const ValueKey('settings-search-clear'),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: Icon(
                    CupertinoIcons.clear_circled_solid,
                    size: 18,
                    color: hintColor,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                    onClear?.call();
                  },
                )
              : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            vertical: isEInk ? 11 : 9,
            horizontal: 8,
          ),
        ),
      ),
    );
  }
}

/// Apple-style uppercase/muted grouped section header.
class AppleSettingsGroupHeader extends StatelessWidget {
  const AppleSettingsGroupHeader({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        top: 20,
        bottom: 7,
        start: 32,
        end: 24,
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          fontSize: 13,
          fontWeight: isEInk ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0.15,
          color: isEInk ? Colors.black : appleSecondaryLabelColor(context),
        ),
        child: child,
      ),
    );
  }
}

/// Apple-style subtle explanatory caption shown below a grouped section card.
class AppleSettingsGroupFooter extends StatelessWidget {
  const AppleSettingsGroupFooter({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        top: 6,
        bottom: 4,
        start: 32,
        end: 24,
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          fontSize: 12.5,
          height: 1.35,
          color: appleSecondaryLabelColor(context),
        ),
        child: child,
      ),
    );
  }
}
