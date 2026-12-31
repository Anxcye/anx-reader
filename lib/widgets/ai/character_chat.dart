import 'dart:async';
import 'dart:convert';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/settings_page/ai_provider_list_page.dart';
import 'package:anx_reader/providers/ai_providers.dart';
import 'package:anx_reader/service/ai/ai_key_rotator.dart';
import 'package:anx_reader/service/ai/index.dart';
import 'package:anx_reader/service/character_chat/character_store.dart';
import 'package:anx_reader/service/character_chat/story.dart';
import 'package:anx_reader/service/character_chat/story_analyzer.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/ai/chat_controls.dart';
import 'package:anx_reader/widgets/common/anx_button.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

part 'character_conversation.dart';

typedef CharacterGenerator = Stream<String> Function(AiProvider, String, String,
    {required bool Function() cancelled});

Future<void> showCharacterChat({
  required BuildContext context,
  required Book book,
  required TypedReaderBridge bridge,
  String? cfi,
  String? selection,
}) =>
    showReaderSheet<void>(
      context: context,
      initialHeight: cfi == null ? .54 : .78,
      fill: true,
      builder: (_) => PointerInterceptor(
        child: CharacterChat(
            book: book, bridge: bridge, cfi: cfi, selection: selection),
      ),
    );

class CharacterChat extends ConsumerStatefulWidget {
  const CharacterChat({
    super.key,
    required this.book,
    required this.bridge,
    this.cfi,
    this.selection,
    this.generate = aiProviderStream,
  });

  final Book book;
  final TypedReaderBridge bridge;
  final String? cfi;
  final String? selection;
  final CharacterGenerator generate;

  @override
  ConsumerState<CharacterChat> createState() => _CharacterChatState();
}

class _CharacterChatState extends ConsumerState<CharacterChat> {
  CharacterStore? _store;
  StoryAnalyzer? _analyzer;
  StoryIndex? _index;
  TextPoint? _point;
  String _prefix = '';
  String _source = '';
  int _completed = 0;
  bool _hasProgress = false;
  bool _loading = true;
  String? _error;
  _Generation? _generation;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation?.stop();
    unawaited(_store?.close());
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final store = _store ?? await CharacterStore.open(widget.book);
      if (!mounted) {
        await store.close();
        return;
      }
      _store = store;
      _index = await store.loadIndex();
      if (_index == null) _hasProgress = await store.hasProgress();
      if (!mounted) return;
      if (widget.cfi != null) {
        final position = await widget.bridge.textPosition(widget.cfi!);
        _prefix = position.prefix;
        _point = (section: position.section, offset: _prefix.length);
      }
      if (!mounted || _index != null) return;
      final sections = await widget.bridge.readSpine(cancelled: () => !mounted);
      if (!mounted) return;
      _analyzer = StoryAnalyzer(sections,
          language: Localizations.localeOf(context).toLanguageTag());
      if (_analyzer!.requests == 0) throw StateError('Empty book');
      _source = sha256.convert(utf8.encode(jsonEncode(sections))).toString();
    } catch (_) {
      if (mounted) _error = L10n.of(context).characterReadFailed;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _clear() async {
    final l10n = L10n.of(context);
    final confirmed = await _confirmDelete(
        context, l10n.characterReset, l10n.characterResetConfirm);
    if (!mounted || !confirmed) return;
    setState(() => _loading = true);
    try {
      await _store!.clear();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        AnxToast.show(l10n.commonFailed);
      }
      return;
    }
    if (!mounted) return;
    _completed = 0;
    _index = null;
    _analyzer = null;
    await _load();
  }

  Future<void> _prepare(AiProvider provider) async {
    if (_generation != null) return;
    final generation = _Generation(ref, provider, widget.generate);
    final store = _store!;
    final source =
        '1/$_source/${_analyzer!.language}/${provider.id}/${provider.model}';
    setState(() {
      _generation = generation;
      _completed = 0;
      _error = null;
    });
    try {
      final index = await _analyzer!.analyze(
        request: generation.run,
        progress: (done) {
          if (mounted) setState(() => _completed = done);
        },
        cancelled: () => generation.stopped,
        checkpoint: await store.resume(source),
        saveCheckpoint: (step, result) =>
            store.checkpoint(source, step, result),
      );
      if (!mounted || generation.stopped) return;
      await store.publish(index);
      _index = index;
      _analyzer = null;
    } catch (e) {
      if (!mounted || generation.stopped) return;
      final l10n = L10n.of(context);
      _error = e is FormatException || e is TypeError
          ? l10n.characterInvalidAnalysis
          : l10n.characterAnalysisFailed;
    } finally {
      if (mounted) setState(() => _generation = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final index = _index;
    if (!_loading && index != null && _point != null) {
      return _Conversation(
        index: index,
        store: _store!,
        point: _point!,
        prefix: _prefix,
        selection: widget.selection ?? '',
        generate: widget.generate,
        onClear: _clear,
      );
    }
    final style = ui.AnxTheme.of(context);
    final provider = _selectedProvider(ref);
    final total = _analyzer?.requests ?? 0;
    final progress = l10n.characterProgress(_completed, total);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ui.AnxLineIcon(ui.AnxGlyph.book, size: 32, color: style.accent),
          const SizedBox(height: 12),
          Text(widget.book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(color: style.text)),
          const SizedBox(height: 16),
          if (_loading)
            ui.AnxProgress(label: l10n.componentLoading)
          else if (_generation != null) ...[
            ui.AnxProgress(label: progress, value: _completed / total),
            const SizedBox(height: 10),
            Text(progress),
            AnxButton.text(
                onPressed: _generation!.stop, child: Text(l10n.commonCancel)),
          ] else if (index != null && _error == null) ...[
            Text(l10n.characterReady, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            AnxButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.commonOk)),
          ] else ...[
            if (_error != null) ...[
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 12),
            ],
            if (total == 0)
              AnxButton(onPressed: _load, child: Text(l10n.commonRetry))
            else ...[
              Text(
                  provider == null
                      ? l10n.characterSetup
                      : l10n.characterNotice(
                          total, '${provider.title} · ${provider.model}'),
                  style: TextStyle(color: style.secondary, height: 1.6)),
              const SizedBox(height: 16),
              Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AnxButton.text(
                        onPressed: () => _settings(context),
                        child: Text(l10n.settingsAiProviders)),
                    if (provider != null)
                      AnxButton(
                        onPressed: () => _prepare(provider),
                        child: Text(_error == null
                            ? l10n.characterPrepare
                            : l10n.commonRetry),
                      ),
                  ]),
            ],
            if (_store != null &&
                (_hasProgress || _completed > 0 || _error != null))
              AnxButton.text(
                  onPressed: _clear, child: Text(l10n.characterReset)),
          ],
        ]),
      ),
    );
  }
}

Future<bool> _confirmDelete(
    BuildContext context, String title, String message) async {
  final l10n = L10n.of(context);
  return await showReaderDialog<bool>(
        context: context,
        builder: (ctx) => ReaderDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            ReaderDialogAction(
                label: l10n.commonCancel,
                onPressed: () => Navigator.pop(ctx, false)),
            ReaderDialogAction(
                label: l10n.commonDelete,
                primary: true,
                onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ) ??
      false;
}

void _settings(BuildContext context) {
  Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AiProviderListPage()));
}

AiProvider? _selectedProvider(WidgetRef ref) {
  ref.watch(aiProvidersProvider);
  final provider = ref.read(aiProvidersProvider.notifier).getSelectedProvider();
  if (provider == null ||
      !provider.enabled ||
      !AiKeyRotator.hasValidKey(provider) ||
      provider.model.trim().isEmpty ||
      provider.url.trim().isEmpty) {
    return null;
  }
  return provider;
}

/// Own just this sheet's stream, including cancellation during an RPM wait.
class _Generation {
  _Generation(this.ref, this.provider, this.generate);

  final WidgetRef ref;
  final AiProvider provider;
  final CharacterGenerator generate;
  StreamIterator<String>? _stream;
  bool stopped = false;

  void stop() {
    stopped = true;
    unawaited(_stream?.cancel());
  }

  Future<String> run(String instructions, String data,
      {ValueChanged<String>? onText}) async {
    if (stopped) throw StateError('Stopped');
    final providers = ref.read(aiProvidersProvider.notifier);
    final current = providers.getProviderById(provider.id);
    if (current == null ||
        current.url != provider.url ||
        current.model != provider.model ||
        current.protocol != provider.protocol) {
      throw StateError('AI provider changed');
    }
    final stream = _stream = StreamIterator(
        generate(current, instructions, data, cancelled: () => stopped));
    var text = '';
    try {
      while (await stream.moveNext().timeout(const Duration(minutes: 3))) {
        if (stopped) break;
        text = stream.current.trim();
        if (text.isNotEmpty) onText?.call(text);
      }
      if (stopped || text.isEmpty) throw StateError('Incomplete response');
      providers.advanceKeyIndex(provider.id);
      return text;
    } finally {
      _stream = null;
      await stream.cancel();
    }
  }
}
