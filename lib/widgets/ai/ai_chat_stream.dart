import 'package:anx_reader/widgets/common/reader_drawer.dart';
import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/models/ai_quick_prompt_chip.dart';
import 'package:anx_reader/providers/ai_chat.dart';
import 'package:anx_reader/providers/ai_history.dart';
import 'package:anx_reader/providers/ai_providers.dart';
import 'package:anx_reader/service/ai/ai_history.dart';
import 'package:anx_reader/service/ai/ai_services.dart';
import 'package:anx_reader/service/ai/index.dart';
import 'package:anx_reader/utils/ai_reasoning_parser.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/ai/chat_controls.dart';
import 'package:anx_reader/widgets/ai/model_picker_dialog.dart';
import 'package:anx_reader/widgets/ai/thinking_panel.dart';
import 'package:anx_reader/widgets/ai/tool_step_tile.dart';
import 'package:anx_reader/widgets/ai/tool_tiles/apply_book_tags_step_tile.dart';
import 'package:anx_reader/widgets/ai/tool_tiles/mindmap_step_tile.dart';
import 'package:anx_reader/widgets/ai/tool_tiles/organize_bookshelf_step_tile.dart';
import 'package:anx_reader/widgets/common/anx_button.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/delete_confirm.dart';
import 'package:anx_reader/widgets/markdown/styled_markdown.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:langchain_core/chat_models.dart';

class AiChatStream extends ConsumerStatefulWidget {
  const AiChatStream({
    super.key,
    this.initialMessage,
    this.sendImmediate = false,
    this.quickPromptChips = const [],
    this.trailing,
    this.onSheet = false,
  });

  final String? initialMessage;
  final bool sendImmediate;
  final List<AiQuickPromptChip> quickPromptChips;
  final List<Widget>? trailing;

  /// The reader sheet already owns the background and its material.
  final bool onSheet;

  @override
  ConsumerState<AiChatStream> createState() => AiChatStreamState();
}

class AiChatStreamState extends ConsumerState<AiChatStream> {
  final TextEditingController inputController = TextEditingController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  Stream<List<ChatMessage>>? _messageStream;
  StreamController<List<ChatMessage>>? _messageController;
  StreamSubscription<List<ChatMessage>>? _messageSubscription;
  final ScrollController _scrollController = ScrollController();
  bool _isStreaming = false;
  late List<String> _suggestedPrompts;
  late List<String> _starterPrompts;
  double _fontSize = 14.0;

  List<({String label, String prompt})> _getQuickPrompts(L10n l10n) => [
        (
          label: l10n.aiQuickPromptExplain,
          prompt: l10n.aiQuickPromptExplainText
        ),
        (
          label: l10n.aiQuickPromptOpinion,
          prompt: l10n.aiQuickPromptOpinionText
        ),
        (
          label: l10n.aiQuickPromptSummary,
          prompt: l10n.aiQuickPromptSummaryText
        ),
        (
          label: l10n.aiQuickPromptAnalyze,
          prompt: l10n.aiQuickPromptAnalyzeText
        ),
        (
          label: l10n.aiQuickPromptSuggest,
          prompt: l10n.aiQuickPromptSuggestText
        ),
      ];

  @override
  void initState() {
    super.initState();
    _starterPrompts = [
      L10n.of(navigatorKey.currentContext!).quickPrompt1,
      L10n.of(navigatorKey.currentContext!).quickPrompt2,
      L10n.of(navigatorKey.currentContext!).quickPrompt3,
      L10n.of(navigatorKey.currentContext!).quickPrompt4,
      L10n.of(navigatorKey.currentContext!).quickPrompt5,
      L10n.of(navigatorKey.currentContext!).quickPrompt6,
      L10n.of(navigatorKey.currentContext!).quickPrompt7,
      L10n.of(navigatorKey.currentContext!).quickPrompt8,
      L10n.of(navigatorKey.currentContext!).quickPrompt9,
      L10n.of(navigatorKey.currentContext!).quickPrompt10,
      L10n.of(navigatorKey.currentContext!).quickPrompt11,
      L10n.of(navigatorKey.currentContext!).quickPrompt12,
    ];
    _fontSize = Prefs().aiChatFontSize;
    inputController.text = widget.initialMessage ?? '';
    _suggestedPrompts = _pickSuggestedPrompts();
    if (widget.sendImmediate) {
      _sendMessage();
    }
    _scrollToBottom();
  }

  @override
  void dispose() {
    inputController.dispose();
    _messageSubscription?.cancel();
    _messageController?.close();
    _scrollController.dispose();
    super.dispose();
  }

  AiProvider? _currentProvider(List<AiProvider> enabledProviders) {
    final selectedId = Prefs().selectedAiService;
    try {
      return enabledProviders.firstWhere((p) => p.id == selectedId);
    } catch (_) {
      return enabledProviders.isNotEmpty ? enabledProviders.first : null;
    }
  }

  String _modelLabel(AiProvider provider) {
    final model = provider.model;
    if (model.trim().isNotEmpty) return model;
    // Fallback: look up default model from built-in templates
    final defaults = buildDefaultAiServices();
    for (final d in defaults) {
      if (d.identifier == provider.id) return d.defaultModel;
    }
    return '';
  }

  void _onProviderSelected(String providerId) {
    if (_isStreaming) return;
    ref.read(aiProvidersProvider.notifier).setSelectedProvider(providerId);
  }

  AiProvider? _providerById(List<AiProvider> providers, String id) {
    for (final p in providers) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<String> _pickSuggestedPrompts() {
    final prompts = List<String>.from(_starterPrompts)..shuffle();
    return prompts.take(3).toList(growable: false);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        if (ui.AnxTheme.maybeOf(context)?.motion == false) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
          return;
        }
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _buildHistoryDrawer(BuildContext context) {
    final historyState = ref.watch(aiHistoryProvider);
    return Column(
      children: [
        ListTile(
          title: Text(L10n.of(context).conversationHistory),
          trailing: DeleteConfirm(
            delete: () => _confirmClearHistory(context),
            deleteIcon: Icon(Icons.delete_sweep),
          ),
        ),
        Expanded(
          child: historyState.when(
            data: (items) {
              if (items.isEmpty) {
                return Center(
                  child: Text(L10n.of(context).noConversationTip),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final entry = items[index];
                  return _buildHistoryTile(context, entry);
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => Center(
              child: Text(L10n.of(context).failedToLoadHistoryTip),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTile(BuildContext context, AiChatHistoryEntry entry) {
    final allProviders = ref.watch(aiProvidersProvider);
    final provider = _providerById(allProviders, entry.serviceId);
    final statusColor =
        entry.completed ? Colors.green : Theme.of(context).colorScheme.tertiary;
    final title = _deriveTitle(entry);
    final subtitle = _buildHistorySubtitle(provider, entry);

    return FilledContainer(
      margin: EdgeInsets.symmetric(horizontal: 8),
      padding: EdgeInsets.all(8),
      radius: 15,
      child: GestureDetector(
        onTap: () => _handleHistoryTap(context, entry),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Text(
                      _formatTimestamp(entry.updatedAt),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
                Spacer(),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.circle, size: 10, color: statusColor),
                    DeleteConfirm(
                        delete: () => _confirmDeleteHistory(context, entry)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _buildHistorySubtitle(AiProvider? provider, AiChatHistoryEntry entry) {
    final serviceLabel = provider?.title ?? entry.serviceId;
    if (entry.model.isEmpty) {
      return serviceLabel;
    }
    return '$serviceLabel · ${entry.model}';
  }

  Widget? _providerLogo(AiProvider? provider) {
    final logo = provider?.logoAsset;
    if (logo == null || logo.isEmpty) return null;
    final dark = ui.AnxTheme.of(context).dark;
    return Container(
      width: 20,
      height: 20,
      padding: dark ? const EdgeInsets.all(2) : null,
      decoration: dark
          ? const BoxDecoration(shape: BoxShape.circle, color: Colors.white)
          : null,
      child: Image.asset(
        logo,
        errorBuilder: (_, __, ___) => const SizedBox(),
      ),
    );
  }

  String _deriveTitle(AiChatHistoryEntry entry) {
    for (final message in entry.messages) {
      if (message is HumanChatMessage) {
        final content = message.contentAsString.trim();
        if (content.isNotEmpty) {
          final firstLine = content.split('\n').first.trim();
          return firstLine;
        }
      }
    }
    if (entry.messages.isNotEmpty) {
      return 'Conversation';
    }
    return 'Empty conversation';
  }

  String _formatTimestamp(int timestamp) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp).toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    final date =
        '${dateTime.year}-${twoDigits(dateTime.month)}-${twoDigits(dateTime.day)}';
    final time = '${twoDigits(dateTime.hour)}:${twoDigits(dateTime.minute)}';
    return '$date $time';
  }

  Future<void> _handleHistoryTap(
    BuildContext context,
    AiChatHistoryEntry entry,
  ) async {
    if (_isStreaming) {
      _cancelStreaming();
    }
    _messageSubscription?.cancel();
    _messageSubscription = null;
    final controller = _messageController;
    if (controller != null && !controller.isClosed) {
      await controller.close();
    }
    if (!mounted || !context.mounted) return;
    _messageController = null;

    ref.read(aiChatProvider.notifier).loadHistoryEntry(entry);

    setState(() {
      _messageStream = null;
      // reset state when switching service
    });

    Navigator.of(context).pop();
    _scrollToBottom();
  }

  Future<void> _confirmDeleteHistory(
    BuildContext context,
    AiChatHistoryEntry entry,
  ) async {
    await ref.read(aiHistoryProvider.notifier).remove(entry.id);

    final currentSessionId = ref.read(aiChatProvider.notifier).currentSessionId;
    if (currentSessionId == entry.id) {
      ref.read(aiChatProvider.notifier).clear();
      setState(() {
        _messageStream = null;
        // reset state when conversation changes
      });
    }
  }

  Future<void> _confirmClearHistory(BuildContext context) async {
    await ref.read(aiHistoryProvider.notifier).clear();
    ref.read(aiChatProvider.notifier).clear();
    setState(() {
      _messageStream = null;
    });
  }

  void _sendMessage({bool isRegenerate = false}) {
    if (_isStreaming) {
      return;
    }

    if (inputController.text.trim().isEmpty) return;
    final message = inputController.text.trim();
    inputController.clear();

    _messageSubscription?.cancel();
    _messageController?.close();

    final controller = StreamController<List<ChatMessage>>();
    final stream = ref.read(aiChatProvider.notifier).sendMessageStream(
          message,
          ref,
          isRegenerate,
        );

    setState(() {
      _messageController = controller;
      _messageStream = controller.stream;
      _isStreaming = true;
    });

    _messageSubscription = stream.listen(
      (event) {
        controller.add(event);
        _scrollToBottom();
      },
      onError: (error, stack) {
        controller.addError(error, stack);
        if (!controller.isClosed) {
          controller.close();
        }
        if (mounted) {
          setState(() {
            _isStreaming = false;
          });
        }
      },
      onDone: () {
        if (!controller.isClosed) {
          controller.close();
        }
        if (mounted) {
          setState(() {
            _isStreaming = false;
          });
        }
      },
      cancelOnError: false,
    );
  }

  void _useQuickPrompt(String prompt, {bool sendImmediately = false}) {
    final existing = inputController.text.trim();
    inputController.text = existing.isEmpty ? prompt : '$prompt $existing';
    inputController.selection = TextSelection.collapsed(
      offset: inputController.text.length,
    );
    if (sendImmediately) {
      _sendMessage();
    }
  }

  void _clearMessage() {
    if (_isStreaming) {
      return;
    }
    _messageSubscription?.cancel();
    _messageSubscription = null;
    _messageController?.close();
    _messageController = null;
    setState(() {
      ref.read(aiChatProvider.notifier).clear();
      _messageStream = null;
      _suggestedPrompts = _pickSuggestedPrompts();
    });
  }

  void _regenerateLastMessage() {
    if (_isStreaming) {
      return;
    }
    final messages = ref.read(aiChatProvider).value;
    if (messages == null || messages.isEmpty) {
      return;
    }

    for (int i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message is HumanChatMessage) {
        final history = messages.take(i).toList(growable: false);
        ref.read(aiChatProvider.notifier).restore(history);
        setState(() {
          inputController.text = message.contentAsString;
          _sendMessage(isRegenerate: true);
        });
        break;
      }
    }
  }

  void _copyMessageContent(String content) {
    final parsed = parseReasoningContent(content);
    final clipboardText = _buildCopyableText(parsed, content);
    Clipboard.setData(ClipboardData(text: clipboardText));
    AnxToast.show(L10n.of(context).notesPageCopied);
  }

  void _cancelStreaming() {
    if (!_isStreaming) return;
    cancelActiveAiRequest();
    _messageSubscription?.cancel();
    _messageSubscription = null;
    _messageController?.close();
    _messageController = null;
    setState(() {
      _isStreaming = false;
      _messageStream = null;
    });
  }

  Widget _fontSizeMenu(BuildContext context) {
    final label = L10n.of(context).aiChatFontSize;
    return ui.AnxPopover(
      dismissLabel: MaterialLocalizations.of(context).closeButtonTooltip,
      label: label,
      preferredHeight: 130,
      anchorBuilder: (_, open) =>
          ChatToolButton(label: label, glyph: ui.AnxGlyph.more, onTap: open),
      contentBuilder: (context, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Text(label)),
            Text('${_fontSize.round()}')
          ]),
          ReaderSlider(
              label: label,
              value: _fontSize,
              min: 10,
              max: 24,
              divisions: 14,
              onChanged: (v) {
                setState(() => _fontSize = v);
                Prefs().aiChatFontSize = v;
              }),
        ]),
      ),
    );
  }

  Widget _providerPicker(
      BuildContext context, List<AiProvider> providers, AiProvider? current) {
    final s = ui.AnxTheme.of(context);
    final l10n = L10n.of(context);
    String label(AiProvider provider) {
      final model = _modelLabel(provider);
      return model.isEmpty ? provider.title : '${provider.title} · $model';
    }

    final name = current == null ? l10n.aiServiceNotConfigured : label(current);
    final logo = _providerLogo(current);
    return ui.AnxPopover(
      label: l10n.settingsAiServices,
      dismissLabel: MaterialLocalizations.of(context).closeButtonTooltip,
      anchorBuilder: (context, open) => ui.AnxPress(
        label: name,
        onTap: _isStreaming || providers.isEmpty ? null : open,
        child: SizedBox(
            height: 44,
            child: Row(children: [
              if (logo != null) ...[logo, const SizedBox(width: 6)],
              Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: s.secondary))),
              const SizedBox(width: 5),
              ui.AnxLineIcon(ui.AnxGlyph.down, size: 14, color: s.secondary),
            ])),
      ),
      contentBuilder: (context, close) =>
          Column(mainAxisSize: MainAxisSize.min, children: [
        for (final provider in providers)
          ui.AnxChoiceRow(
            radio: true,
            label: label(provider),
            selected: provider.id == current?.id,
            onTap: () {
              close();
              _onProviderSelected(provider.id);
            },
          ),
      ]),
    );
  }

  Future<void> _editModel(AiProvider provider) async {
    final selected = await showModelPickerDialog(
        context: context, provider: provider, currentModel: provider.model);
    if (mounted && selected != null && selected != provider.model) {
      ref
          .read(aiProvidersProvider.notifier)
          .updateProvider(provider.copyWith(model: selected));
    }
  }

  ChatMessage? _getLastAssistantMessage() {
    final messages = ref.watch(aiChatProvider).asData?.value;
    if (messages == null || messages.isEmpty) {
      return null;
    }

    for (int i = messages.length - 1; i >= 0; i--) {
      if (messages[i] is AIChatMessage) {
        return messages[i];
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final s = ui.AnxTheme.of(context);
    final providers =
        ref.watch(aiProvidersProvider).where((p) => p.enabled).toList();
    final current = _currentProvider(providers);
    Widget buildEmptyState() => ChatStarters(
        chips: widget.quickPromptChips,
        suggestions: _suggestedPrompts,
        onPrompt: _useQuickPrompt);

    // Keep Material descendants (Markdown, selection and action labels) on
    // the same readable foreground as the Anx sheet, including in ink mode.
    final base = Theme.of(context);
    final chatTheme = base.copyWith(
      brightness: s.dark ? Brightness.dark : Brightness.light,
      colorScheme: base.colorScheme.copyWith(
        brightness: s.dark ? Brightness.dark : Brightness.light,
        primary: s.accent,
        onPrimary: s.onAccent,
        surface: s.panel,
        surfaceContainerLowest: s.panel,
        surfaceContainerLow: s.tint(.025),
        surfaceContainer: s.tint(.04),
        surfaceContainerHigh: s.wash,
        surfaceContainerHighest: s.wash,
        primaryContainer: s.tint(.10),
        onPrimaryContainer: s.text,
        onSurface: s.text,
        onSurfaceVariant: s.secondary,
        outline: s.line,
      ),
      textTheme: base.textTheme.apply(bodyColor: s.text, displayColor: s.text),
      iconTheme: base.iconTheme.copyWith(color: s.text),
    );
    return Theme(
      data: chatTheme,
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: widget.onSheet ? Colors.transparent : s.canvas,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: SafeArea(
              bottom: false,
              child: Row(children: [
                ChatToolButton(
                    label: l10n.history,
                    glyph: ui.AnxGlyph.clock,
                    onTap: () => _scaffoldKey.currentState?.openDrawer()),
                Expanded(
                    child: Text(l10n.aiChat,
                        style: TextStyle(
                            color: s.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis)),
                ChatToolButton(
                    label: l10n.aiNewChat,
                    glyph: ui.AnxGlyph.edit,
                    onTap: _isStreaming ? null : _clearMessage),
                _fontSizeMenu(context),
                ...?widget.trailing,
              ])),
        ),
        drawer: ReaderDrawer(
          child: _buildHistoryDrawer(context),
        ),
        body: EnvVar.isAppStore &&
                Prefs().shouldShowHint(HintKey.aiDataSharingConsent)
            ? _buildDataSharingConsent(context)
            : LayoutBuilder(
                builder: (context, box) => Column(
                      children: [
                        Expanded(
                          child: _messageStream != null
                              ? StreamBuilder<List<ChatMessage>>(
                                  stream: _messageStream,
                                  builder: (context, snapshot) {
                                    if (!snapshot.hasData) {
                                      return const ReaderSkeleton();
                                    }

                                    final messages = snapshot.data!;
                                    if (messages.isEmpty) {
                                      return buildEmptyState();
                                    }

                                    return _buildMessageList(messages);
                                  },
                                )
                              : ref.watch(aiChatProvider).when(
                                    data: (messages) {
                                      if (messages.isEmpty) {
                                        return buildEmptyState();
                                      }

                                      return _buildMessageList(messages);
                                    },
                                    loading: () => const ReaderSkeleton(),
                                    error: (error, stack) =>
                                        Center(child: Text('error: $error')),
                                  ),
                        ),
                        ChatComposer(
                          input: inputController,
                          shortcuts: _getQuickPrompts(l10n),
                          onShortcut: (text) => _useQuickPrompt(text),
                          providerPicker:
                              _providerPicker(context, providers, current),
                          onEditModel: current == null
                              ? null
                              : () => _editModel(current),
                          streaming: _isStreaming,
                          onSubmit: _sendMessage,
                          onStop: _cancelStreaming,
                          compact: box.maxHeight < 270,
                        ),
                      ],
                    )),
      ),
    );
  }

  Widget _buildDataSharingConsent(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final theme = Theme.of(context);
    final maxWidth = MediaQuery.of(context).size.width * 0.9;
    final constrainedWidth = maxWidth > 500 ? 500.0 : maxWidth;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constrainedWidth),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: chatCardColor(s),
              borderRadius: s.corners(20),
              border: Border.all(color: s.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.privacy_tip_outlined,
                  size: 56,
                  color: s.accent,
                ),
                const SizedBox(height: 20),
                Text(
                  L10n.of(context).aiDataSharingTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: s.text,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  L10n.of(context).aiDataSharingContent,
                  style: theme.textTheme.bodyMedium?.copyWith(color: s.text),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                AnxButton(
                  onPressed: () {
                    Prefs().setShowHint(HintKey.aiDataSharingConsent, false);
                    setState(() {});
                  },
                  child: Text(L10n.of(context).aiDataSharingAgree),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageList(List<ChatMessage> messages) {
    return ListView.builder(
      controller: _scrollController,
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final isStreaming =
            _messageStream != null && index == messages.length - 1;
        return _buildMessageItem(message, index, isStreaming);
      },
    );
  }

  Widget _buildMessageItem(
    ChatMessage message,
    int index,
    bool isStreaming,
  ) {
    final s = ui.AnxTheme.of(context);
    final isUser = message is HumanChatMessage;
    final content = chatMessageDisplayContent(message);
    final parsed = parseReasoningContent(content);
    final isLongMessage = content.length > 300;
    final lastAssistantMessage = _getLastAssistantMessage();

    return Padding(
      padding: EdgeInsets.only(
        bottom: 8.0,
        left: isUser ? 8.0 : 0,
        right: isUser ? 0 : 8.0,
      ),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              key: ValueKey('aiChatBubble-$index'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: chatCardColor(s, isUser: isUser),
                border: Border.all(color: s.line),
                borderRadius: s.corners(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  isUser
                      ? _buildCollapsibleText(content, isLongMessage)
                      : _buildAssistantTimeline(parsed, isStreaming),
                  if (!isUser)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        children: [
                          if (identical(message, lastAssistantMessage))
                            TextButton(
                              onPressed: _regenerateLastMessage,
                              child: Text(L10n.of(context).aiRegenerate),
                            ),
                          TextButton(
                            onPressed: () => _copyMessageContent(content),
                            child: Text(L10n.of(context).commonCopy),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  String _buildCopyableText(ParsedReasoning parsed, String fallback) {
    final buffer = StringBuffer();
    var hasWrittenSection = false;

    void startSection() {
      if (hasWrittenSection) {
        buffer.writeln();
      } else {
        hasWrittenSection = true;
      }
    }

    // void appendField(String label, String? value) {
    //   final trimmed = value?.trim();
    //   if (trimmed != null && trimmed.isNotEmpty) {
    //     buffer.writeln('$label: $trimmed');
    //   }
    // }

    for (final entry in parsed.timeline) {
      switch (entry.type) {
        case ParsedReasoningEntryType.reply:
          final text = entry.text?.trim();
          if (text != null && text.isNotEmpty) {
            startSection();
            buffer.writeln(text);
          }
          break;
        case ParsedReasoningEntryType.tool:
          // final step = entry.toolStep;
          // if (step != null) {
          //   startSection();
          //   buffer.writeln('[${step.name} (${step.status})]');
          //   appendField('Input', step.input);
          //   appendField('Output', step.output);
          //   appendField('Error', step.error);
          // }
          break;
      }
    }

    final copyText = buffer.toString().trimRight();
    if (copyText.isEmpty) {
      return fallback;
    }
    return copyText;
  }

  Widget _buildAssistantTimeline(ParsedReasoning parsed, bool isStreaming) {
    if (parsed.timeline.isEmpty) {
      return isStreaming ? const ReaderSkeleton() : const SizedBox.shrink();
    }

    final reasoningWidgets = _buildTimelineWidgets(
      parsed.reasoningTimeline,
      fontSize: (_fontSize - 1).clamp(11.0, _fontSize).toDouble(),
    );
    final answerWidgets = _buildTimelineWidgets(
      parsed.answerTimeline,
      fontSize: _fontSize,
    );
    final widgets = <Widget>[];

    if (reasoningWidgets.isNotEmpty) {
      widgets.add(ThinkingPanel(children: reasoningWidgets));
    }
    if (answerWidgets.isNotEmpty) {
      if (widgets.isNotEmpty) {
        widgets.add(const SizedBox(height: 8));
      }
      widgets.addAll(answerWidgets);
    } else if (widgets.isEmpty && isStreaming) {
      widgets.add(const ReaderSkeleton());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  List<Widget> _buildTimelineWidgets(
    List<ParsedReasoningEntry> timeline, {
    required double fontSize,
  }) {
    final widgets = <Widget>[];
    for (var i = 0; i < timeline.length; i++) {
      final entry = timeline[i];
      switch (entry.type) {
        case ParsedReasoningEntryType.reply:
          if (entry.text != null && entry.text!.trim().isNotEmpty) {
            widgets.add(
              StyledMarkdown(
                data: entry.text!,
                selectable: true,
                fontSize: fontSize,
              ),
            );
          }
          break;
        case ParsedReasoningEntryType.tool:
          if (entry.toolStep != null) {
            widgets.add(_buildToolTile(entry.toolStep!));
          }
          break;
      }

      if (i != timeline.length - 1) {
        widgets.add(const SizedBox(height: 8));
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

  Widget _buildCollapsibleText(String text, bool isLongMessage) {
    if (!isLongMessage) {
      return SelectableText(
        text,
        style:
            TextStyle(fontSize: _fontSize, color: ui.AnxTheme.of(context).text),
        selectionControls: MaterialTextSelectionControls(),
      );
    }

    return _CollapsibleText(text: text, fontSize: _fontSize);
  }
}

class _CollapsibleText extends StatefulWidget {
  const _CollapsibleText({required this.text, this.fontSize = 14.0});

  final String text;
  final double fontSize;

  @override
  State<_CollapsibleText> createState() => _CollapsibleTextState();
}

class _CollapsibleTextState extends State<_CollapsibleText> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isExpanded)
          SelectableText(
            widget.text,
            style: TextStyle(
                fontSize: widget.fontSize, color: ui.AnxTheme.of(context).text),
            selectionControls: MaterialTextSelectionControls(),
          )
        else
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0, .68, 1],
            ).createShader(bounds),
            child: SelectableText(
              widget.text.substring(0, 300),
              style: TextStyle(
                fontSize: widget.fontSize,
                color: ui.AnxTheme.of(context).text,
              ),
              selectionControls: MaterialTextSelectionControls(),
            ),
          ),
        TextButton(
          onPressed: () {
            setState(() {
              _isExpanded = !_isExpanded;
            });
          },
          child: Text(_isExpanded
              ? L10n.of(context).aiHintCollapse
              : L10n.of(context).aiHintExpand),
        ),
      ],
    );
  }
}
