import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/ai_quick_prompt_chip.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Chat surfaces share a quiet, text-readable tint rather than mixing the
/// host's Material surfaces into the reader's own panel.
Color chatCardColor(ui.AnxTheme s, {bool isUser = false}) {
  final tone = s.ink ? s.panel : s.tint(isUser ? .10 : .025);
  return s.liquid ? tone.withValues(alpha: isUser ? .88 : .60) : tone;
}

class ChatToolButton extends StatelessWidget {
  const ChatToolButton({
    super.key,
    required this.label,
    required this.glyph,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final ui.AnxGlyph glyph;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = ui.AnxTheme.of(context);
    return ui.AnxTooltip(
      message: label,
      child: ui.AnxPress(
        label: label,
        radius: 22,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: primary
                  ? BoxDecoration(
                      color: onTap == null
                          ? (theme.ink ? theme.panel : theme.track)
                          : theme.accent,
                      border: onTap == null && theme.ink
                          ? Border.all(color: theme.text)
                          : null,
                      shape: BoxShape.circle,
                    )
                  : null,
              child: ui.AnxLineIcon(
                glyph,
                color: onTap == null
                    ? theme.secondary
                    : primary
                        ? theme.onAccent
                        : theme.text,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shortcuts occupy the available conversation space, including on split screens.
class ChatStarters extends StatelessWidget {
  const ChatStarters({
    super.key,
    required this.chips,
    required this.suggestions,
    required this.onPrompt,
  });
  final List<AiQuickPromptChip> chips;
  final List<String> suggestions;
  final void Function(String prompt, {bool sendImmediately}) onPrompt;

  ui.AnxGlyph _glyph(IconData icon) {
    if (icon == Icons.account_tree_outlined) return ui.AnxGlyph.tree;
    if (icon == Icons.menu_book_rounded) return ui.AnxGlyph.book;
    if (icon == Icons.person_outline) return ui.AnxGlyph.person;
    return ui.AnxGlyph.document;
  }

  @override
  Widget build(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final options = [
      for (final chip in chips) (chip.label, chip.prompt, _glyph(chip.icon)),
      if (chips.isEmpty)
        for (final prompt in suggestions) (prompt, prompt, ui.AnxGlyph.spark),
    ];
    return LayoutBuilder(builder: (context, box) {
      if (box.maxHeight < 52) return const SizedBox.shrink();
      final compact = box.maxHeight < 270;
      return Center(
        child: SingleChildScrollView(
          primary: false,
          padding:
              EdgeInsets.symmetric(vertical: compact ? 4 : 16, horizontal: 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 364),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!compact) ...[
                ui.AnxLineIcon(ui.AnxGlyph.spark, size: 32, color: s.accent),
                const SizedBox(height: 16),
              ],
              for (final (label, prompt, glyph) in options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    onLongPress: () => onPrompt(prompt, sendImmediately: true),
                    child: ui.AnxPress(
                      onTap: () => onPrompt(prompt),
                      label: label,
                      radius: 20,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: 16, vertical: compact ? 10 : 14),
                        decoration: BoxDecoration(
                          color: chatCardColor(s),
                          border: Border.all(color: s.line),
                          borderRadius: s.corners(20),
                        ),
                        child: Row(children: [
                          ui.AnxLineIcon(glyph, color: s.accent, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(label,
                                  style: TextStyle(
                                      color: s.text,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500))),
                          const SizedBox(width: 8),
                          ui.AnxLineIcon(
                              Directionality.of(context) == TextDirection.rtl
                                  ? ui.AnxGlyph.left
                                  : ui.AnxGlyph.right,
                              color: s.secondary,
                              size: 16),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
    });
  }
}

class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.input,
    required this.shortcuts,
    required this.onShortcut,
    required this.providerPicker,
    required this.onEditModel,
    required this.streaming,
    required this.onSubmit,
    required this.onStop,
    required this.compact,
  });
  final TextEditingController input;
  final List<({String label, String prompt})> shortcuts;
  final ValueChanged<String> onShortcut;
  final Widget providerPicker;
  final VoidCallback? onEditModel;
  final VoidCallback onSubmit, onStop;
  final bool streaming, compact;

  @override
  Widget build(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final l10n = L10n.of(context);
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!compact)
          SingleChildScrollView(
            primary: false,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(spacing: 7, children: [
              for (final item in shortcuts)
                ui.AnxChip(
                    label: item.label, onTap: () => onShortcut(item.prompt)),
            ]),
          ),
        Container(
          key: const ValueKey('aiChatComposer'),
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 4),
          decoration: BoxDecoration(
            color: chatCardColor(s),
            borderRadius: s.corners(25),
            border: Border.all(color: s.line),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: input,
              decoration: InputDecoration(
                filled: false,
                hintText: l10n.aiHintInputPlaceholder,
                hintStyle: TextStyle(color: s.secondary),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              style: TextStyle(fontSize: 16, color: s.text),
              minLines: 1,
              maxLines: compact ? 1 : 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSubmit(),
            ),
            Row(children: [
              Expanded(child: providerPicker),
              if (onEditModel != null)
                ChatToolButton(
                    label: l10n.aiModelSwitchTitle,
                    glyph: ui.AnxGlyph.sliders,
                    onTap: onEditModel),
              ValueListenableBuilder(
                valueListenable: input,
                builder: (_, value, __) => ChatToolButton(
                  label: streaming ? l10n.aiStopResponse : l10n.aiSendMessage,
                  glyph: streaming ? ui.AnxGlyph.stop : ui.AnxGlyph.up,
                  primary: true,
                  onTap: streaming
                      ? onStop
                      : value.text.trim().isEmpty
                          ? null
                          : onSubmit,
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}
