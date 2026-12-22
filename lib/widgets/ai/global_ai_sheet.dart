import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/ai/ai_chat_stream.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:flutter/material.dart';

/// Opens the global AI assistant inside the unified progressive sheet
/// (Half ~48% -> Full ~94% on narrow screens, side split on wide screens).
Future<void> openGlobalAiProgressiveSheet(
  BuildContext context, {
  SheetDetent initialDetent = SheetDetent.half,
}) {
  return showProgressiveSheet<void>(
    context: context,
    title: L10n.of(context).navBarAI,
    initialDetent: initialDetent,
    expandOnKeyboard: true,
    builder: (_) => const AiChatStream(),
  );
}
