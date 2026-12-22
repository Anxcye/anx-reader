import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_note_ai.dart';
import 'package:anx_reader/providers/reading_note_ai_organizer.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ReadingNoteAiReviewPage extends ConsumerWidget {
  const ReadingNoteAiReviewPage({super.key, required this.book});
  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final organizer = ref.watch(readingNoteAiOrganizerProvider(book.id));
    final bg = appleGroupedBackgroundColor(context);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(L10n.of(context).readingNoteAiReviewTitle),
        actions: [
          TextButton(
            onPressed: () => _abandon(context, ref),
            child: Text(L10n.of(context).readingNoteAiAbandon),
          ),
        ],
      ),
      body: SafeArea(
        child: organizer.when(
          loading: () => AppleNotesLoadingView(
              label: L10n.of(context).notesLoadingAiSuggestions),
          error: (error, _) => AppleNotesEmptyState(
            icon: Icons.error_outline_rounded,
            title: L10n.of(context).notesLoadError,
            subtitle: error.toString(),
          ),
          data: (state) => _body(context, ref, state),
        ),
      ),
    );
  }

  Widget _body(
      BuildContext context, WidgetRef ref, ReadingNoteAiOrganizerState state) {
    final isEInk = isSettingsEInkMode(context);
    final batch = state.activeBatch;
    if (batch == null) {
      return AppleNotesEmptyState(
        icon: Icons.auto_awesome_outlined,
        title: L10n.of(context).readingNoteAiEmpty,
      );
    }
    if (state.isGenerating ||
        batch.status == ReadingNoteAiBatchStatus.running) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppleNotesLoadingView(label: L10n.of(context).readingNoteAiRunning),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => ref
                  .read(readingNoteAiOrganizerProvider(book.id).notifier)
                  .cancel(),
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(L10n.of(context).readingNoteAiCancel),
            ),
          ),
        ]),
      );
    }
    if (batch.status == ReadingNoteAiBatchStatus.failed) {
      return AppleNotesEmptyState(
        icon: Icons.error_outline_rounded,
        title: L10n.of(context).notesAiFailed,
        subtitle: batch.error ?? L10n.of(context).notesTryLater,
        action: SizedBox(
          height: 48,
          child: FilledButton.icon(
            style: isEInk
                ? FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(),
                  )
                : null,
            onPressed: () => ref
                .read(readingNoteAiOrganizerProvider(book.id).notifier)
                .retry(book),
            icon: const Icon(Icons.refresh),
            label: Text(L10n.of(context).readingNoteAiRetry),
          ),
        ),
      );
    }
    return Column(children: [
      Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: Text(
                L10n.of(context).notesSuggestionCount(
                    (state.suggestions.length).toString(),
                    (batch.remainingCount > 0
                            ? L10n.of(context).notesRemainingSuffix(
                                batch.remainingCount.toString())
                            : '')
                        .toString()),
              ),
            ),
            if (batch.model?.isNotEmpty == true)
              Text('${batch.providerId ?? ''} · ${batch.model}'),
          ]),
        ),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
          children: [
            for (final suggestion in state.suggestions)
              _SuggestionCard(book: book, suggestion: suggestion),
            if (batch.remainingCount > 0)
              Card(
                elevation: 0,
                child: ListTile(
                  minTileHeight: 56,
                  leading: const Icon(Icons.queue_outlined),
                  title: Text(L10n.of(context)
                      .readingNoteAiRemaining(batch.remainingCount)),
                  subtitle: Text(L10n.of(context).notesBatchCompleteHint),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          if (state.suggestions.any(
              (item) => item.status == ReadingNoteAiSuggestionStatus.adopted))
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => _undoBatch(context, ref),
                icon: const Icon(Icons.undo),
                label: Text(L10n.of(context).readingNoteAiUndoBatch),
              ),
            ),
          if (batch.status == ReadingNoteAiBatchStatus.completed &&
              batch.remainingCount > 0)
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: () => ref
                    .read(readingNoteAiOrganizerProvider(book.id).notifier)
                    .startNext(book),
                icon: const Icon(Icons.navigate_next),
                label: Text(L10n.of(context)
                    .readingNoteAiStartNext(batch.remainingCount)),
              ),
            ),
          if (batch.status == ReadingNoteAiBatchStatus.completed &&
              batch.remainingCount == 0)
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => ref
                    .read(readingNoteAiOrganizerProvider(book.id).notifier)
                    .clearCompleted(),
                icon: const Icon(Icons.cleaning_services_outlined),
                label: Text(L10n.of(context).readingNoteAiClear),
              ),
            ),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: state.suggestions.any((item) =>
                      item.status == ReadingNoteAiSuggestionStatus.pending)
                  ? () => _applyAll(context, ref)
                  : null,
              icon: const Icon(Icons.done_all),
              label: Text(L10n.of(context).readingNoteAiApplyAll),
            ),
          ),
        ]),
      ),
    ]);
  }

  Future<void> _applyAll(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(readingNoteAiOrganizerProvider(book.id).notifier)
          .applyAll();
    } catch (error) {
      if (context.mounted)
        AnxToast.show(L10n.of(context).notesApplyFailed((error).toString()));
    }
  }

  Future<void> _abandon(BuildContext context, WidgetRef ref) async {
    await ref.read(readingNoteAiOrganizerProvider(book.id).notifier).abandon();
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _undoBatch(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(readingNoteAiOrganizerProvider(book.id).notifier)
          .undoBatch();
    } catch (_) {
      if (context.mounted) AnxToast.show(L10n.of(context).notesSomeEdited);
    }
  }
}

class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard({required this.book, required this.suggestion});
  final Book book;
  final ReadingNoteAiSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(readingNoteAiOrganizerProvider(book.id).notifier);
    final pending = suggestion.status == ReadingNoteAiSuggestionStatus.pending;
    return AppleNoteSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.auto_awesome, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(suggestion.suggestedTitle.isEmpty
                ? L10n.of(context).notesUntitledSuggestion
                : suggestion.suggestedTitle),
          ),
          Text(_statusLabel(context, suggestion.status)),
        ]),
        if (suggestion.suggestedTitle.isNotEmpty)
          _field(
            context,
            ref,
            ReadingNoteAiAdoptableField.title,
            L10n.of(context).readingNoteAiFieldTitle,
            suggestion.suggestedTitle,
            pending,
          ),
        if (suggestion.suggestedBody.isNotEmpty)
          _field(
            context,
            ref,
            ReadingNoteAiAdoptableField.aiBlock,
            L10n.of(context).readingNoteAiFieldBody,
            suggestion.suggestedBody,
            pending,
          ),
        if (suggestion.suggestedTags.isNotEmpty)
          _field(
            context,
            ref,
            ReadingNoteAiAdoptableField.tags,
            L10n.of(context).readingNoteAiFieldTags,
            suggestion.suggestedTags.join(' · '),
            pending,
          ),
        if (suggestion.existingTopicIds.isNotEmpty ||
            suggestion.newTopics.isNotEmpty)
          _field(
            context,
            ref,
            ReadingNoteAiAdoptableField.topics,
            L10n.of(context).readingNoteAiFieldTopics,
            [
              ...suggestion.existingTopicIds,
              ...suggestion.newTopics.map((item) => item['title'])
            ].join(' · '),
            pending,
          ),
        const SizedBox(height: 8),
        if (pending)
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => notifier.ignore(suggestion),
                child: Text(L10n.of(context).readingNoteAiIgnore),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () => _apply(context, notifier),
                child: Text(L10n.of(context).readingNoteAiApply),
              ),
            ),
          ])
        else if (suggestion.status == ReadingNoteAiSuggestionStatus.adopted)
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => _undo(context, notifier),
              icon: const Icon(Icons.undo),
              label: Text(L10n.of(context).readingNoteAiUndo),
            ),
          ),
      ]),
    );
  }

  Widget _field(
      BuildContext context,
      WidgetRef ref,
      ReadingNoteAiAdoptableField field,
      String title,
      String content,
      bool enabled) {
    final selected = suggestion.selectedFields.contains(field);
    return CheckboxListTile(
      value: selected,
      onChanged: enabled
          ? (value) => ref
              .read(readingNoteAiOrganizerProvider(book.id).notifier)
              .toggleField(suggestion, field, value == true)
          : null,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(title),
      subtitle: Text(content),
    );
  }

  Future<void> _apply(
      BuildContext context, ReadingNoteAiOrganizerController notifier) async {
    try {
      await notifier.applyOne(suggestion);
    } catch (error) {
      if (context.mounted)
        AnxToast.show(L10n.of(context).notesApplyFailed((error).toString()));
    }
  }

  Future<void> _undo(
      BuildContext context, ReadingNoteAiOrganizerController notifier) async {
    try {
      await notifier.undo(suggestion);
    } catch (_) {
      if (context.mounted) AnxToast.show(L10n.of(context).notesEdited);
    }
  }

  String _statusLabel(
          BuildContext context, ReadingNoteAiSuggestionStatus status) =>
      switch (status) {
        ReadingNoteAiSuggestionStatus.pending => L10n.of(context).notesPending,
        ReadingNoteAiSuggestionStatus.adopted => L10n.of(context).notesAdopted,
        ReadingNoteAiSuggestionStatus.ignored => L10n.of(context).notesIgnored,
        ReadingNoteAiSuggestionStatus.archived =>
          L10n.of(context).notesArchived,
      };
}
