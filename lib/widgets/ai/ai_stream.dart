import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/ai/index.dart';
import 'package:anx_reader/service/ai/prompt_generate.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/markdown/styled_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/ai/thinking_panel.dart';
import 'package:anx_reader/utils/ai_reasoning_parser.dart';
import 'package:anx_reader/widgets/ai/tool_step_tile.dart';
import 'package:anx_reader/widgets/ai/tool_tiles/mindmap_step_tile.dart';
import 'package:anx_reader/widgets/ai/tool_tiles/organize_bookshelf_step_tile.dart';
import 'package:anx_reader/widgets/ai/tool_tiles/apply_book_tags_step_tile.dart';

class AiStream extends ConsumerStatefulWidget {
  const AiStream({
    super.key,
    required this.prompt,
    this.identifier,
    this.config,
    this.canCopy = true,
    this.regenerate = false,
    this.useAgent = false,
  });

  final PromptTemplatePayload prompt;
  final String? identifier;
  final Map<String, String>? config;
  final bool canCopy;
  final bool regenerate;
  final bool useAgent;

  @override
  AiStreamState createState() => AiStreamState();
}

class AiStreamState extends ConsumerState<AiStream> {
  late Stream<String> stream;

  @override
  void initState() {
    super.initState();
    stream = _createStream(widget.regenerate);
  }

  Stream<String> _createStream(bool regenerate) {
    final messages = widget.prompt.buildMessages();
    return aiGenerateStream(
      messages,
      identifier: widget.identifier,
      config: widget.config,
      regenerate: regenerate,
      useAgent: widget.useAgent,
      ref: ref,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(snapshot.error.toString());
        }

        if (!snapshot.hasData) {
          return SizedBox(
              width: 300, height: 60, child: const ReaderSkeleton());
        }

        final l10n = L10n.of(context);
        final data = snapshot.data!;
        final parsed = parseReasoningContent(data);
        final answerWidgets = _buildTimeline(parsed.answerTimeline);
        final reasoningWidgets = _buildTimeline(
          parsed.reasoningTimeline,
          fontSize: 13,
        );
        final isCompleted = snapshot.connectionState == ConnectionState.done;

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (reasoningWidgets.isNotEmpty)
                ThinkingPanel(children: reasoningWidgets),
              if (reasoningWidgets.isNotEmpty && answerWidgets.isNotEmpty)
                const SizedBox(height: 8),
              if (answerWidgets.isNotEmpty)
                ...answerWidgets
              else if (!isCompleted)
                const ReaderSkeleton()
              else
                const SizedBox.shrink(),
              if (widget.canCopy)
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        setState(() {
                          stream = _createStream(true);
                        });
                      },
                      child: Text(l10n.aiRegenerate),
                    ),
                    TextButton(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: data));
                        AnxToast.show(l10n.notesPageCopied);
                      },
                      child: Text(l10n.commonCopy),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildTimeline(
    List<ParsedReasoningEntry> timeline, {
    double? fontSize,
  }) {
    final widgets = <Widget>[];
    for (var i = 0; i < timeline.length; i++) {
      final entry = timeline[i];
      switch (entry.type) {
        case ParsedReasoningEntryType.reply:
          if (entry.text != null && entry.text!.trim().isNotEmpty) {
            widgets.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: StyledMarkdown(
                  data: entry.text!,
                  selectable: true,
                  fontSize: fontSize,
                ),
              ),
            );
          }
          break;
        case ParsedReasoningEntryType.tool:
          if (entry.toolStep != null) {
            widgets.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: _buildToolTile(entry.toolStep!),
              ),
            );
          }
          break;
      }
      if (i != timeline.length - 1) {
        widgets.add(const SizedBox(height: 4));
      }
    }
    return widgets;
  }

  Widget _buildToolTile(ParsedToolStep step) {
    if (step.name == 'bookshelf_organize') {
      return OrganizeBookshelfStepTile(step: step);
    }
    if (step.name == 'mindmap_draw') {
      return MindmapStepTile(step: step);
    }
    if (step.name == 'apply_book_tags') {
      return ApplyBookTagsStepTile(step: step);
    }
    return ToolStepTile(step: step);
  }
}
