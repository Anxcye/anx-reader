import 'package:anx_reader/service/ai/quick_prompt_chips.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/ai/ai_chat_stream.dart';
import 'package:flutter/material.dart';

void showHomeAiSheet(BuildContext context) {
  showReaderSheet<void>(
    context: context,
    initialHeight: .89,
    fill: true,
    minFillHeight: 160,
    builder: (_) => const AiPage(),
  );
}

class AiPage extends StatelessWidget {
  const AiPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AiChatStream(
        onSheet: true,
        quickPromptChips: buildDefaultAiQuickPromptChips(context));
  }
}
