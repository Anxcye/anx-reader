part of 'character_chat.dart';

class _Conversation extends ConsumerStatefulWidget {
  const _Conversation({
    required this.index,
    required this.store,
    required this.point,
    required this.prefix,
    required this.selection,
    required this.generate,
    required this.onClear,
  });

  final StoryIndex index;
  final CharacterStore store;
  final TextPoint point;
  final String prefix;
  final String selection;
  final CharacterGenerator generate;
  final VoidCallback onClear;

  @override
  ConsumerState<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends ConsumerState<_Conversation> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final List<CharacterView> _views;
  CharacterView? _view;
  StorySession? _session;
  List<int> _ids = [];
  bool _history = false;
  bool _busy = false;
  String? _error;
  _Generation? _generation;
  String _question = '';
  String _answer = '';

  @override
  void initState() {
    super.initState();
    _views = widget.index.at(widget.point)?.views ?? [];
    _view = _views.singleOrNull;
    _load();
  }

  @override
  void dispose() {
    _generation?.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({Future<void> Function()? change}) async {
    if (_busy || _generation != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await change?.call();
      if (!mounted) return;
      final ids = await widget.store.sessions();
      final session = await widget.store.read(ids.first, widget.index);
      if (!mounted) return;
      if (_ids.firstOrNull != ids.first) _input.clear();
      _ids = ids;
      _session = session;
    } catch (_) {
      if (!mounted) return;
      _session = null;
      _error = L10n.of(context).failedToLoadHistoryTip;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final l10n = L10n.of(context);
    final confirmed = await _confirmDelete(
        context, l10n.characterSession(_ids.first), l10n.characterRemove);
    if (mounted && confirmed) {
      await _load(change: () => widget.store.deleteSession(_ids.first));
    }
  }

  Future<void> _send(AiProvider provider) async {
    final text = _input.text.trim();
    final view = _view;
    final session = _session;
    if (_busy ||
        _generation != null ||
        text.isEmpty ||
        view == null ||
        session == null) {
      return;
    }
    final generation = _Generation(ref, provider, widget.generate);
    final id = _ids.first;
    setState(() {
      _generation = generation;
      _error = null;
      _question = text;
      _input.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    try {
      final prompt = session.prompt(widget.point, view,
          book: widget.index,
          prefix: widget.prefix,
          question: text,
          language: Localizations.localeOf(context).languageCode);
      final reply = await generation.run(prompt, text, onText: (value) {
        if (mounted) setState(() => _answer = value);
      });
      if (!mounted || generation.stopped) return;
      final turn = Encounter(widget.point, view, text, reply);
      await widget.store.append(id, turn);
      session.turns.add(turn);
    } catch (_) {
      if (!mounted) return;
      if (!generation.stopped) _error = L10n.of(context).characterReplyFailed;
      _input.text = _input.text.isEmpty ? text : '$text\n${_input.text}';
    } finally {
      if (mounted) {
        setState(() {
          _generation = null;
          _question = '';
          _answer = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final s = ui.AnxTheme.of(context);
    final provider = _selectedProvider(ref);
    final session = _session;
    final view = _view;
    final active = _generation != null;
    if (_busy) {
      return Center(child: ui.AnxProgress(label: l10n.componentLoading));
    }
    if (session == null) {
      return Center(
          child: AnxButton(
              onPressed: _load, child: Text('$_error · ${l10n.commonRetry}')));
    }

    final choosing = view == null && !_history;
    final title =
        _history ? l10n.conversationHistory : view?.name ?? l10n.characterChat;
    final subtitle =
        _history || choosing ? l10n.characterSession(_ids.first) : view!.moment;
    return Column(children: [
      Row(children: [
        if (_history || (!choosing && _views.length > 1))
          ChatToolButton(
              label: l10n.historyBack,
              glyph: ui.AnxGlyph.back,
              onTap: active
                  ? null
                  : () => setState(() {
                        if (_history) {
                          _history = false;
                        } else {
                          _view = null;
                          _input.clear();
                          _error = null;
                        }
                      })),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w600, color: s.text)),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: s.secondary)),
        ])),
        if (!_history)
          ChatToolButton(
              label: l10n.conversationHistory,
              glyph: ui.AnxGlyph.clock,
              onTap: active ? null : () => setState(() => _history = true)),
        if (_history) ...[
          ChatToolButton(
              label: l10n.commonDelete,
              glyph: ui.AnxGlyph.trash,
              onTap: _remove),
          ChatToolButton(
              label: l10n.aiNewChat,
              glyph: ui.AnxGlyph.add,
              onTap: () => _load(change: () async {
                    await widget.store.activate();
                    _history = false;
                  })),
        ],
        ChatToolButton(
            label: l10n.historyClose,
            glyph: ui.AnxGlyph.close,
            onTap: () => Navigator.pop(context)),
      ]),
      const SizedBox(height: 8),
      if (_history)
        Expanded(child: _transcript(context, session))
      else if (choosing)
        Expanded(
            child: Material(
                type: MaterialType.transparency,
                child: ListView(primary: false, children: [
                  _excerpt(context),
                  const SizedBox(height: 16),
                  Text(_views.isEmpty
                      ? l10n.characterUnavailable
                      : l10n.characterChoose),
                  const SizedBox(height: 8),
                  for (final role in _views)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(role.name),
                      subtitle: Text(role.moment),
                      trailing: const ui.AnxLineIcon(ui.AnxGlyph.forward),
                      onTap: () => setState(() => _view = role),
                    ),
                ])))
      else ...[
        Expanded(child: _messages(context, session, view!)),
        if (provider == null)
          AnxButton.text(
              onPressed: () => _settings(context),
              child: Text(l10n.characterSetup))
        else
          ChatComposer(
            input: _input,
            shortcuts: const [],
            onShortcut: (_) {},
            providerPicker: Text('${provider.title} · ${provider.model}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: s.secondary, fontSize: 12)),
            onEditModel: active ? null : () => _settings(context),
            streaming: active,
            onSubmit: () => _send(provider),
            onStop: () => _generation?.stop(),
            compact: true,
          ),
      ],
    ]);
  }

  Widget _excerpt(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: BoxDecoration(
          border:
              BorderDirectional(start: BorderSide(color: s.accent, width: 2))),
      child: Text(widget.selection,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(height: 1.6, color: s.secondary)),
    );
  }

  Widget _messages(
      BuildContext context, StorySession session, CharacterView view) {
    final l10n = L10n.of(context);
    final known = session.currentTurns(widget.point, view);
    final current = known.where((turn) => turn.at(widget.point, view)).toList();
    final previous =
        known.where((turn) => !turn.at(widget.point, view)).firstOrNull;
    final revised = current.length <
        session.turns.where((turn) => turn.at(widget.point, view)).length;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ListView(
        controller: _scroll,
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 10),
        children: [
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (_generation != null)
            _exchange(context, _question,
                _answer.isEmpty ? l10n.aiThinking : _answer),
          for (final turn in current)
            _exchange(context, turn.question, turn.answer),
          if (revised)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(l10n.characterRevisited)),
          if (previous != null)
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(l10n.characterPrevious(previous.view.moment),
                    style: TextStyle(
                        color: ui.AnxTheme.of(context).secondary,
                        fontSize: 13)))
          else if (current.isEmpty && _generation == null && !revised)
            Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(l10n.characterStart(view.name))),
          _excerpt(context),
        ],
      ),
    );
  }

  Widget _transcript(BuildContext context, StorySession session) {
    final l10n = L10n.of(context);
    return ListView(primary: false, children: [
      Text(l10n.characterSessionsHint,
          style: TextStyle(color: ui.AnxTheme.of(context).secondary)),
      const SizedBox(height: 8),
      DropdownButton<int>(
        isExpanded: true,
        value: _ids.first,
        items: [
          for (final id in _ids)
            DropdownMenuItem(value: id, child: Text(l10n.characterSession(id))),
        ],
        onChanged: (id) {
          if (id != null && id != _ids.first) {
            _load(change: () => widget.store.activate(id));
          }
        },
      ),
      for (final turn in session.turns) ...[
        Text('${turn.view.name} · ${turn.view.moment}',
            style: TextStyle(color: ui.AnxTheme.of(context).secondary)),
        _exchange(context, turn.question, turn.answer),
      ],
      AnxButton.text(
          onPressed: widget.onClear, child: Text(l10n.characterReset)),
    ]);
  }

  Widget _exchange(BuildContext context, String question, String answer) {
    final s = ui.AnxTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
                borderRadius: s.corners(16),
                color: chatCardColor(s, isUser: true),
                border: s.ink ? Border.all(color: s.text) : null),
            child: SelectableText(question,
                style: TextStyle(color: s.text, height: 1.5)),
          ),
        ),
        const SizedBox(height: 12),
        SelectableText(answer,
            style: TextStyle(color: s.text, height: 1.65, fontSize: 16)),
      ]),
    );
  }
}
