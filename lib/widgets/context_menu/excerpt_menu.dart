import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/enums/selection_menu_action.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/selection_snapshot.dart';
import 'package:anx_reader/providers/ai_workspace.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/material.dart';

String selectionActionLabel(
  BuildContext context,
  SelectionMenuAction action, {
  bool dictionary = false,
  bool generating = false,
  bool hasAnnotation = false,
  bool hasIdea = false,
}) {
  final l = L10n.of(context);
  return switch (action) {
    SelectionMenuAction.highlight =>
      hasAnnotation ? l.selectionRemoveHighlight : l.selectionHighlight,
    SelectionMenuAction.lookupOrTranslate =>
      dictionary ? l.contextMenuLookup : l.contextMenuTranslate,
    SelectionMenuAction.ai =>
      generating ? l.selectionStopAndExplain : l.selectionAskAi,
    SelectionMenuAction.bringToQuestion => l.selectionBringToQuestion,
    SelectionMenuAction.addToVocabulary => l.contextMenuAddToVocabulary,
    SelectionMenuAction.copy => l.contextMenuCopy,
    SelectionMenuAction.webSearch => l.contextMenuWebSearch,
    SelectionMenuAction.paragraphTranslate => l.contextMenuParagraphTranslate,
    SelectionMenuAction.narrate => l.contextMenuNarrate,
    SelectionMenuAction.saveDifficulty => l.selectionMenuSaveDifficulty,
    SelectionMenuAction.note =>
      hasIdea ? l.selectionEditIdea : l.selectionWriteIdea,
    SelectionMenuAction.share => l.contextMenuShare,
  };
}

IconData selectionActionIcon(
  SelectionMenuAction action, {
  bool hasAnnotation = false,
  bool hasIdea = false,
}) =>
    switch (action) {
      SelectionMenuAction.highlight => hasAnnotation
          ? Icons.format_color_reset_outlined
          : Icons.border_color_outlined,
      SelectionMenuAction.lookupOrTranslate => Icons.menu_book_outlined,
      SelectionMenuAction.ai => Icons.auto_awesome_outlined,
      SelectionMenuAction.bringToQuestion => Icons.chat_bubble_outline,
      SelectionMenuAction.addToVocabulary => Icons.library_add_outlined,
      SelectionMenuAction.copy => Icons.copy_outlined,
      SelectionMenuAction.webSearch => Icons.language,
      SelectionMenuAction.paragraphTranslate => Icons.translate,
      SelectionMenuAction.narrate => Icons.headphones_outlined,
      SelectionMenuAction.saveDifficulty => Icons.inventory_2_outlined,
      SelectionMenuAction.note =>
        hasIdea ? Icons.sticky_note_2_outlined : Icons.edit_note_outlined,
      SelectionMenuAction.share => Icons.share_outlined,
    };

/// WeRead-inspired floating selection bubble with in-place highlight style &
/// 5-color palette, existing idea preview, and collapsible range precision
/// controls. Automatically degrades to monochrome high-contrast bar on E-INK.
class ExcerptMenu extends StatelessWidget {
  const ExcerptMenu({
    super.key,
    required this.controller,
    required this.actions,
    required this.dictionary,
    required this.onAction,
    required this.onMore,
    required this.onClose,
    required this.onRange,
    required this.onAdjust,
    required this.onExtend,
    required this.onUndoExtension,
    required this.onShowEnd,
    this.onStyleChanged,
    this.onOpenIdea,
    this.hasAnnotation = false,
    this.showStyleBar = false,
    this.activeStyleType = 'highlight',
    this.activeStyleColor = 'F6D55C',
    this.existingIdeaPreview = '',
    this.generating = false,
  });

  final AiWorkspaceController controller;
  final List<SelectionMenuAction> actions;
  final bool dictionary;
  final bool generating;
  final bool hasAnnotation;
  final bool showStyleBar;
  final String activeStyleType;
  final String activeStyleColor;
  final String existingIdeaPreview;
  final ValueChanged<SelectionMenuAction> onAction;
  final void Function(String type, String color)? onStyleChanged;
  final VoidCallback? onOpenIdea;
  final VoidCallback onMore;
  final VoidCallback onClose;
  final ValueChanged<SelectionRangeType> onRange;
  final void Function(String endpoint, int direction, String unit) onAdjust;
  final VoidCallback onExtend;
  final VoidCallback onUndoExtension;
  final VoidCallback onShowEnd;

  @override
  Widget build(BuildContext context) {
    final selection = controller.selection;
    if (selection == null) return const SizedBox.shrink();
    final l = L10n.of(context);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = Prefs().eInkMode || tokens.isEInk;
    final minimum = isEInk ? 56.0 : tokens.minTapTarget;
    final adjusting = controller.selectionToolPage == SelectionToolPage.range;
    final hasIdea = existingIdeaPreview.trim().isNotEmpty;
    final inheritedTheme = Theme.of(context);
    final isDarkApp = inheritedTheme.brightness == Brightness.dark;

    // WeRead-style sleek dark charcoal bubble in normal mode; strict monochrome
    // white surface with black borders in E-INK mode.
    final bubbleBg = isEInk
        ? Colors.white
        : isDarkApp
            ? const Color(0xFF2B313C)
            : const Color(0xFF23272F);
    final bubbleFg = isEInk ? Colors.black : Colors.white;
    final bubbleMutedFg =
        isEInk ? Colors.black : Colors.white.withValues(alpha: 0.68);
    final bubbleDivider =
        isEInk ? Colors.black : Colors.white.withValues(alpha: 0.12);
    final bubbleAccent =
        isEInk ? Colors.black : const Color(0xFF5CB3FF);

    final theme = isEInk
        ? inheritedTheme.copyWith(
            colorScheme: const ColorScheme.light(
              primary: Colors.black,
              onPrimary: Colors.white,
              secondary: Colors.black,
              onSecondary: Colors.white,
              secondaryContainer: Colors.white,
              onSecondaryContainer: Colors.black,
              surface: Colors.white,
              onSurface: Colors.black,
              outline: Colors.black,
              error: Colors.black,
            ),
          )
        : inheritedTheme.copyWith(
            colorScheme: ColorScheme.dark(
              primary: bubbleAccent,
              onPrimary: Colors.black,
              secondary: bubbleAccent,
              onSecondary: Colors.black,
              secondaryContainer: Colors.white.withValues(alpha: 0.16),
              onSecondaryContainer: Colors.white,
              surface: bubbleBg,
              onSurface: bubbleFg,
              outline: Colors.white.withValues(alpha: 0.28),
              error: const Color(0xFFFF8A80),
            ),
          );

    final rangeButtonStyle = OutlinedButton.styleFrom(
      minimumSize: Size(48, minimum),
      foregroundColor: bubbleFg,
      side: BorderSide(
        color: isEInk ? Colors.black : bubbleDivider,
        width: isEInk ? 1.2 : 1,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isEInk ? 0 : 8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );

    final styleBarContent = (!adjusting && showStyleBar)
        ? _buildStylePaletteBar(
            context: context,
            isEInk: isEInk,
            minimum: minimum,
            fg: bubbleFg,
            mutedFg: bubbleMutedFg,
            dividerColor: bubbleDivider,
            accent: bubbleAccent,
          )
        : const SizedBox.shrink();

    return Theme(
      data: theme,
      child: Material(
        color: bubbleBg,
        elevation: isEInk ? 0 : tokens.elevation,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(isEInk ? 0 : tokens.bubbleRadius),
          side: BorderSide(
            color: isEInk ? Colors.black : bubbleDivider,
            width: isEInk ? 1.5 : tokens.borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact header strip: live selected excerpt + adjust + close
              Row(
                children: [
                  if (adjusting)
                    IconButton(
                      tooltip: l.selectionReturn,
                      constraints: BoxConstraints(
                        minWidth: minimum,
                        minHeight: minimum,
                      ),
                      color: bubbleFg,
                      onPressed: () => controller
                          .setSelectionToolPage(SelectionToolPage.actions),
                      icon: const Icon(Icons.arrow_back, size: 20),
                    ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        selection.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: bubbleMutedFg,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                  if (!adjusting && selection.supportsRangeSelection)
                    TextButton(
                      onPressed: () => controller
                          .setSelectionToolPage(SelectionToolPage.range),
                      style: TextButton.styleFrom(
                        minimumSize: Size(48, minimum),
                        foregroundColor: bubbleMutedFg,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        l.selectionAdjustRange,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  IconButton(
                    tooltip: l.selectionContinue,
                    constraints: BoxConstraints(
                      minWidth: minimum,
                      minHeight: minimum,
                    ),
                    color: bubbleMutedFg,
                    onPressed: onClose,
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ),

              if (!adjusting) ...[
                Divider(height: 1, color: bubbleDivider),
                const SizedBox(height: 4),
                _buildActionBar(
                  context: context,
                  minimum: minimum,
                  fg: bubbleFg,
                  accent: bubbleAccent,
                  hasIdea: hasIdea,
                  isEInk: isEInk,
                ),
                if (isEInk || Prefs().reduceMotion)
                  styleBarContent
                else
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: styleBarContent,
                  ),
                if (hasIdea)
                  _buildIdeaPreviewStrip(
                    context: context,
                    isEInk: isEInk,
                    fg: bubbleFg,
                    mutedFg: bubbleMutedFg,
                    dividerColor: bubbleDivider,
                  ),
              ] else ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in [
                      SelectionRangeType.word,
                      SelectionRangeType.sentence,
                      SelectionRangeType.paragraph,
                    ])
                      OutlinedButton(
                        style: rangeButtonStyle,
                        onPressed: () => onRange(type),
                        child: Text(switch (type) {
                          SelectionRangeType.word => l.selectionRangeWord,
                          SelectionRangeType.sentence =>
                            l.selectionRangeSentence,
                          _ => l.selectionRangeParagraph,
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final endpoint in ['start', 'end'])
                      Builder(
                        builder: (context) {
                          final isSelected =
                              controller.selectionEndpoint == endpoint;
                          return ChoiceChip(
                            showCheckmark: true,
                            visualDensity: isEInk
                                ? const VisualDensity(vertical: 4)
                                : VisualDensity.standard,
                            color: WidgetStateProperty.resolveWith((states) {
                              final selected =
                                  states.contains(WidgetState.selected);
                              if (isEInk) {
                                return selected ? Colors.black : Colors.white;
                              }
                              return selected
                                  ? const Color(0xFF284260)
                                  : const Color(0xFF343842);
                            }),
                            checkmarkColor:
                                isEInk ? Colors.white : bubbleAccent,
                            side: BorderSide(
                              color: isEInk
                                  ? Colors.black
                                  : (isSelected
                                      ? bubbleAccent.withValues(alpha: 0.7)
                                      : bubbleDivider),
                            ),
                            labelStyle: TextStyle(
                              color: isEInk
                                  ? (isSelected ? Colors.white : Colors.black)
                                  : (isSelected ? bubbleAccent : bubbleFg),
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            label: Text(
                              endpoint == 'start'
                                  ? l.selectionAdjustStart
                                  : l.selectionAdjustEnd,
                            ),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            selected: isSelected,
                            onSelected: (_) =>
                                controller.setSelectionRangeOptions(
                              endpoint: endpoint,
                            ),
                          );
                        },
                      ),
                    SizedBox(
                      height: minimum,
                      child: DropdownButton<String>(
                        dropdownColor: bubbleBg,
                        value: controller.selectionUnit,
                        itemHeight: minimum,
                        style: TextStyle(color: bubbleFg),
                        items: [
                          DropdownMenuItem(
                            value: 'character',
                            child: Text(l.selectionUnitCharacter),
                          ),
                          DropdownMenuItem(
                            value: 'word',
                            child: Text(l.selectionUnitWord),
                          ),
                          DropdownMenuItem(
                            value: 'sentence',
                            child: Text(l.selectionUnitSentence),
                          ),
                        ],
                        onChanged: (value) =>
                            controller.setSelectionRangeOptions(unit: value),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final direction in [-1, 1])
                      OutlinedButton.icon(
                        style: rangeButtonStyle,
                        onPressed: _canAdjust(selection, direction)
                            ? () => onAdjust(
                                  controller.selectionEndpoint,
                                  direction,
                                  controller.selectionUnit,
                                )
                            : null,
                        icon: Icon(
                          direction < 0
                              ? Icons.chevron_left
                              : Icons.chevron_right,
                        ),
                        label: Text(
                          direction < 0
                              ? l.selectionMoveEarlier
                              : l.selectionMoveLater,
                        ),
                      ),
                    OutlinedButton(
                      style: rangeButtonStyle,
                      onPressed: selection.canExtendNextPage ? onExtend : null,
                      child: Text(
                        selection.flow == 'scrolled'
                            ? l.selectionExtendScreen
                            : l.selectionExtendPage,
                      ),
                    ),
                    if (selection.canUndoExtension)
                      OutlinedButton(
                        style: rangeButtonStyle,
                        onPressed: onUndoExtension,
                        child: Text(l.selectionUndoExtension),
                      ),
                    OutlinedButton(
                      style: rangeButtonStyle,
                      onPressed:
                          selection.canShowSelectionEnd ? onShowEnd : null,
                      child: Text(l.selectionShowEnd),
                    ),
                  ],
                ),
                if (!selection.canExtendNextPage)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      selection.extensionUnavailableReason == 'chapterEnd'
                          ? l.selectionChapterEnd
                          : l.selectionExtensionUnsupported,
                      style: TextStyle(color: bubbleMutedFg, fontSize: 12),
                    ),
                  ),
              ],

              if (controller.selectionBusy)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.selectionSaving,
                    style: TextStyle(color: bubbleMutedFg, fontSize: 12),
                  ),
                ),
              if (controller.selectionError case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionBar({
    required BuildContext context,
    required double minimum,
    required Color fg,
    required Color accent,
    required bool hasIdea,
    required bool isEInk,
  }) {
    final l = L10n.of(context);
    final totalItems = actions.length + 1; // + More
    final scale = MediaQuery.textScalerOf(context).scale(1.0);

    Widget buildItem({
      required Key? key,
      required IconData icon,
      required String label,
      required VoidCallback? onTap,
      bool highlighted = false,
      double? width,
    }) {
      final isInvertedEInk = isEInk && highlighted;
      final itemColor = isInvertedEInk
          ? Colors.white
          : (highlighted ? accent : fg);
      return SizedBox(
        width: width,
        child: Material(
          color: isInvertedEInk ? Colors.black : Colors.transparent,
          borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: 46, minHeight: minimum),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20, color: itemColor),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.15,
                        fontWeight:
                            highlighted ? FontWeight.w600 : FontWeight.w500,
                        color: itemColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Mirror WeRead ToolbarLinearLayout: distribute equally when items fit,
        // fall back to smooth horizontal scroll when narrow or scaled up.
        final minPerItem = (50.0 * scale.clamp(1.0, 1.8));
        final needsScroll =
            constraints.maxWidth < totalItems * minPerItem || totalItems > 6;

        final children = <Widget>[
          for (final action in actions)
            buildItem(
              key: ValueKey('selection-action-${action.name}'),
              icon: selectionActionIcon(
                action,
                hasAnnotation: hasAnnotation,
                hasIdea: hasIdea,
              ),
              label: selectionActionLabel(
                context,
                action,
                dictionary: dictionary,
                generating: generating,
                hasAnnotation: hasAnnotation,
                hasIdea: hasIdea,
              ),
              highlighted:
                  action == SelectionMenuAction.highlight && hasAnnotation,
              onTap: controller.selectionBusy ? null : () => onAction(action),
            ),
          buildItem(
            key: const ValueKey('selection-action-more'),
            icon: Icons.more_horiz,
            label: l.contextMenuMore,
            onTap: controller.selectionBusy ? null : onMore,
          ),
        ];

        if (needsScroll) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final child in children)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: child,
                  ),
              ],
            ),
          );
        }

        return Row(
          children: [
            for (final child in children) Expanded(child: child),
          ],
        );
      },
    );
  }

  Widget _buildStylePaletteBar({
    required BuildContext context,
    required bool isEInk,
    required double minimum,
    required Color fg,
    required Color mutedFg,
    required Color dividerColor,
    required Color accent,
  }) {
    final l = L10n.of(context);
    String styleLabel(String type) => switch (type) {
          'underline' => l.selectionStraightUnderline,
          'squiggly' => l.selectionSquigglyStyle,
          _ => l.selectionHighlighterStyle,
        };

    final styleChips = [
      for (final option in notesType)
        _buildStyleChip(
          key: ValueKey('selection-style-${option.type}'),
          icon: option.icon,
          label: styleLabel(option.type),
          selected: activeStyleType == option.type,
          isEInk: isEInk,
          minimum: minimum,
          fg: fg,
          mutedFg: mutedFg,
          accent: accent,
          onTap: controller.selectionBusy
              ? null
              : () {
                  final nextColor =
                      Prefs().annotationColorForStyle(option.type);
                  onStyleChanged?.call(option.type, nextColor);
                },
        ),
    ];

    final colorDots = [
      for (final color in notesColors)
        _buildColorDot(
          key: ValueKey('selection-color-$color'),
          hex: color,
          selected: activeStyleColor.toUpperCase() == color.toUpperCase(),
          onTap: controller.selectionBusy
              ? null
              : () => onStyleChanged?.call(activeStyleType, color),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
        Divider(height: 1, color: dividerColor),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            if (isEInk) {
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: styleChips,
              );
            }
            if (constraints.maxWidth >= 420) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < styleChips.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    styleChips[i],
                  ],
                  Container(
                    width: 1,
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: dividerColor,
                  ),
                  for (var i = 0; i < colorDots.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    colorDots[i],
                  ],
                ],
              );
            }
            // Compact phone width: show all 3 style pills and all 5 colors
            // simultaneously without horizontal scrolling.
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < styleChips.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      styleChips[i],
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: colorDots,
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildStyleChip({
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required bool isEInk,
    required double minimum,
    required Color fg,
    required Color mutedFg,
    required Color accent,
    required VoidCallback? onTap,
  }) {
    final bg = selected
        ? (isEInk ? Colors.black : accent.withValues(alpha: 0.22))
        : Colors.transparent;
    final contentColor = selected
        ? (isEInk ? Colors.white : accent)
        : mutedFg;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(isEInk ? 0 : 999),
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: isEInk ? minimum : 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(isEInk ? 0 : 999),
          border: Border.all(
            color: selected
                ? (isEInk ? Colors.black : accent.withValues(alpha: 0.6))
                : (isEInk ? Colors.black : Colors.white.withValues(alpha: 0.16)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: contentColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: contentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorDot({
    required Key key,
    required String hex,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final swatch = Color(int.parse('0xFF$hex'));
    return InkWell(
      key: key,
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: swatch,
            border: Border.all(
              color: selected ? Colors.white : Colors.white.withValues(alpha: 0.3),
              width: selected ? 2.5 : 1,
            ),
          ),
          child: selected
              ? const Icon(Icons.check, size: 15, color: Colors.black87)
              : null,
        ),
      ),
    );
  }

  Widget _buildIdeaPreviewStrip({
    required BuildContext context,
    required bool isEInk,
    required Color fg,
    required Color mutedFg,
    required Color dividerColor,
  }) {
    final l = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        key: const ValueKey('selection-idea-preview'),
        borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
        onTap: controller.selectionBusy ? null : onOpenIdea,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isEInk
                ? Colors.white
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(isEInk ? 0 : 10),
            border: Border.all(
              color: isEInk ? Colors.black : dividerColor,
              width: isEInk ? 1.2 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.sticky_note_2_outlined, size: 16, color: mutedFg),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.selectionIdeaPreviewLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: mutedFg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      existingIdeaPreview.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: fg, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 18, color: mutedFg),
            ],
          ),
        ),
      ),
    );
  }

  bool _canAdjust(SelectionSnapshot selection, int direction) =>
      controller.selectionEndpoint == 'start'
          ? direction < 0
              ? selection.canAdjustStartPrevious
              : selection.canAdjustStartNext
          : direction < 0
              ? selection.canAdjustEndPrevious
              : selection.canAdjustEndNext;
}
