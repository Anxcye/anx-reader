import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/vocabulary_item.dart';
import 'package:anx_reader/providers/vocabulary.dart';
import 'package:anx_reader/service/dictionary/pronunciation_player.dart';
import 'package:anx_reader/service/vocabulary_webdav_sync_service.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class VocabularyPage extends ConsumerStatefulWidget {
  const VocabularyPage({super.key, this.controller});

  final ScrollController? controller;

  @override
  ConsumerState<VocabularyPage> createState() => _VocabularyPageState();
}

class _VocabularyPageState extends ConsumerState<VocabularyPage> {
  bool _dueOnly = false;
  bool _flashcardMode = false;
  int _flashcardIndex = 0;
  bool _flashcardRevealed = false;
  bool _isBackingUp = false;
  bool _isSyncing = false;
  final Set<String> _expandedIds = {};

  @override
  Widget build(BuildContext context) {
    final vocabularyState = ref.watch(vocabularyProvider);
    final summaryState = ref.watch(vocabularySummaryProvider);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final isZh = _isChineseLocale(context);
    final hasItems = vocabularyState.valueOrNull?.isNotEmpty ?? false;

    return ColoredBox(
      color: tokens.bgCanvas,
      child: ListView(
        controller: widget.controller,
        physics: isEInk ? const ClampingScrollPhysics() : null,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          _VocabularySummary(
            summaryState: summaryState,
            tokens: tokens,
          ),
          const SizedBox(height: 12),
          _VocabularyWebdavPanel(
            webdavEnabled: Prefs().webdavStatus,
            isBackingUp: _isBackingUp,
            isSyncing: _isSyncing,
            tokens: tokens,
            onBackup: _backupToWebdav,
            onSync: _syncWithWebdav,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.list_alt_outlined),
                    label: Text(L10n.of(context).vocabularyAllWords),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(L10n.of(context).vocabularyDueReview),
                  ),
                ],
                selected: {_dueOnly},
                onSelectionChanged: (selection) {
                  final dueOnly = selection.first;
                  setState(() {
                    _dueOnly = dueOnly;
                    _flashcardIndex = 0;
                    _flashcardRevealed = false;
                    _expandedIds.clear();
                  });
                  ref.read(vocabularyProvider.notifier).load(dueOnly: dueOnly);
                },
              ),
              if (hasItems)
                OutlinedButton.icon(
                  key: const ValueKey('vocabulary-flashcard-mode-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget),
                    foregroundColor:
                        _flashcardMode ? tokens.accentPrimary : tokens.textPrimary,
                    backgroundColor: isEInk
                        ? (_flashcardMode ? Colors.black : Colors.white)
                        : (_flashcardMode
                            ? tokens.accentPrimary.withValues(alpha: 0.12)
                            : tokens.bgSurface),
                    side: BorderSide(
                      color: isEInk ? Colors.black : tokens.borderHairline,
                      width: tokens.borderWidth,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.cardRadius),
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _flashcardMode = !_flashcardMode;
                      _flashcardIndex = 0;
                      _flashcardRevealed = false;
                    });
                  },
                  icon: Icon(
                    _flashcardMode
                        ? Icons.view_agenda_outlined
                        : Icons.style_outlined,
                    size: 18,
                    color: isEInk
                        ? (_flashcardMode ? Colors.white : Colors.black)
                        : (_flashcardMode
                            ? tokens.accentPrimary
                            : tokens.textPrimary),
                  ),
                  label: Text(
                    _flashcardMode
                        ? (isZh ? '列表视图' : 'Card List')
                        : (isZh ? '闪卡速记' : 'Flashcards'),
                    style: TextStyle(
                      color: isEInk
                          ? (_flashcardMode ? Colors.white : Colors.black)
                          : (_flashcardMode
                              ? tokens.accentPrimary
                              : tokens.textPrimary),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          vocabularyState.when(
            data: (items) {
              if (items.isEmpty) {
                return _EmptyVocabulary(dueOnly: _dueOnly, tokens: tokens);
              }

              if (_flashcardMode) {
                final safeIndex = _flashcardIndex.clamp(0, items.length - 1);
                return _VocabularyFlashcardDeck(
                  key: const ValueKey('vocabulary-flashcard-deck'),
                  items: items,
                  index: safeIndex,
                  revealed: _flashcardRevealed,
                  tokens: tokens,
                  isZh: isZh,
                  onToggleReveal: () => setState(() {
                    _flashcardRevealed = !_flashcardRevealed;
                  }),
                  onPrev: safeIndex > 0
                      ? () => setState(() {
                            _flashcardIndex = safeIndex - 1;
                            _flashcardRevealed = false;
                          })
                      : null,
                  onNext: safeIndex < items.length - 1
                      ? () => setState(() {
                            _flashcardIndex = safeIndex + 1;
                            _flashcardRevealed = false;
                          })
                      : null,
                  onHard: (item) => _reviewFlashcard(
                    item.id,
                    safeIndex,
                    () => ref.read(vocabularyProvider.notifier).markHard(item),
                  ),
                  onFamiliar: (item) => _reviewFlashcard(
                    item.id,
                    safeIndex,
                    () =>
                        ref.read(vocabularyProvider.notifier).markFamiliar(item),
                  ),
                  onMastered: (item) => _reviewFlashcard(
                    item.id,
                    safeIndex,
                    () =>
                        ref.read(vocabularyProvider.notifier).markMastered(item),
                    message: L10n.of(context).vocabularyMarkedMastered,
                  ),
                );
              }

              return _VocabularyCardFlow(
                items: items,
                expandedIds: _expandedIds,
                onToggle: _toggleExpanded,
                onHard: (item) => _review(
                  () => ref.read(vocabularyProvider.notifier).markHard(item),
                ),
                onFamiliar: (item) => _review(
                  () => ref
                      .read(vocabularyProvider.notifier)
                      .markFamiliar(item),
                ),
                onMastered: (item) => _review(
                  () => ref
                      .read(vocabularyProvider.notifier)
                      .markMastered(item),
                  message: L10n.of(context).vocabularyMarkedMastered,
                ),
                onRemove: (item) => _review(
                  () => ref.read(vocabularyProvider.notifier).remove(item),
                  message: L10n.of(context).vocabularyRemoved,
                ),
              );
            },
            error: (error, stackTrace) => Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.bgSurface,
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                border: Border.all(
                  color: tokens.borderHairline,
                  width: tokens.borderWidth,
                ),
              ),
              child: Text('${L10n.of(context).commonFailed}: $error'),
            ),
            loading: () => Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: isEInk
                    ? Text(
                        isZh ? '加载生词本…' : 'Loading vocabulary…',
                        style: const TextStyle(color: Colors.black),
                      )
                    : const CircularProgressIndicator(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reviewFlashcard(
    String reviewedId,
    int currentIndex,
    Future<void> Function() action, {
    String? message,
  }) async {
    await _review(action, message: message);
    if (!mounted) return;
    final nextItems =
        ref.read(vocabularyProvider).valueOrNull ?? const <VocabularyItem>[];
    setState(() {
      _flashcardRevealed = false;
      if (nextItems.isEmpty) {
        _flashcardIndex = 0;
      } else if (!nextItems.any((e) => e.id == reviewedId)) {
        _flashcardIndex = currentIndex.clamp(0, nextItems.length - 1);
      } else {
        _flashcardIndex = (currentIndex + 1) % nextItems.length;
      }
    });
  }

  void _toggleExpanded(String id) {
    setState(() {
      if (!_expandedIds.remove(id)) {
        _expandedIds.add(id);
      }
    });
  }

  Future<void> _review(
    Future<void> Function() action, {
    String? message,
  }) async {
    await action();
    ref.invalidate(vocabularySummaryProvider);
    if (message != null) {
      AnxToast.show(message);
    }
  }

  Future<void> _backupToWebdav() async {
    if (_isBackingUp || _isSyncing) return;
    final successMessage = _vocabularyBackupSuccessMessage(context);
    final failedPrefix = _vocabularyBackupFailedPrefix(context);

    setState(() {
      _isBackingUp = true;
    });

    try {
      final result = await VocabularyWebdavSyncService.backup();
      if (!mounted) return;
      AnxToast.show(successMessage(result.finalCount));
    } catch (e) {
      if (!mounted) return;
      AnxToast.show('$failedPrefix: ${_friendlySyncError(context, e)}');
    } finally {
      if (mounted) {
        setState(() {
          _isBackingUp = false;
        });
      }
    }
  }

  Future<void> _syncWithWebdav() async {
    if (_isBackingUp || _isSyncing) return;
    final successMessage = _vocabularySyncSuccessMessage(context);
    final failedPrefix = _vocabularySyncFailedPrefix(context);

    setState(() {
      _isSyncing = true;
    });

    try {
      final result = await VocabularyWebdavSyncService.sync();
      if (!mounted) return;
      await ref.read(vocabularyProvider.notifier).load(dueOnly: _dueOnly);
      ref.invalidate(vocabularySummaryProvider);
      AnxToast.show(successMessage(result.changedCount, result.finalCount));
    } catch (e) {
      if (!mounted) return;
      AnxToast.show('$failedPrefix: ${_friendlySyncError(context, e)}');
    } finally {
      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }
}

class _VocabularyWebdavPanel extends StatelessWidget {
  const _VocabularyWebdavPanel({
    required this.webdavEnabled,
    required this.isBackingUp,
    required this.isSyncing,
    required this.tokens,
    required this.onBackup,
    required this.onSync,
  });

  final bool webdavEnabled;
  final bool isBackingUp;
  final bool isSyncing;
  final AnxEditorialTokens tokens;
  final VoidCallback onBackup;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEInk = tokens.isEInk;
    final busy = isBackingUp || isSyncing;
    final enabled = webdavEnabled && !busy;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.cloud_sync_outlined,
                size: 18,
                color: tokens.accentPrimary,
              ),
              const SizedBox(width: 8),
              Text(
                _vocabularyWebdavTitle(context),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            webdavEnabled
                ? _vocabularyWebdavEnabledTip(context)
                : _vocabularyWebdavDisabledTip(context),
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(tokens.minTapTarget, isEInk ? tokens.minTapTarget : 40),
                ),
                onPressed: enabled ? onBackup : null,
                icon: isBackingUp
                    ? (isEInk
                        ? const Icon(Icons.hourglass_top_rounded, size: 16)
                        : const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ))
                    : const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  isBackingUp
                      ? _vocabularyBackingUp(context)
                      : _vocabularyBackupAction(context),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: Size(tokens.minTapTarget, isEInk ? tokens.minTapTarget : 40),
                ),
                onPressed: enabled ? onSync : null,
                icon: isSyncing
                    ? (isEInk
                        ? const Icon(Icons.hourglass_top_rounded, size: 16)
                        : const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ))
                    : const Icon(Icons.sync_outlined),
                label: Text(
                  isSyncing
                      ? L10n.of(context).webdavSyncing
                      : L10n.of(context).settingsSyncWebdavSyncNow,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VocabularySummary extends StatelessWidget {
  const _VocabularySummary({
    required this.summaryState,
    required this.tokens,
  });

  final AsyncValue<VocabularySummary> summaryState;
  final AnxEditorialTokens tokens;

  @override
  Widget build(BuildContext context) {
    return summaryState.when(
      data: (summary) {
        return Row(
          children: [
            Expanded(
              child: _SummaryCard(
                label: L10n.of(context).vocabularyTotal,
                value: summary.total.toString(),
                icon: Icons.menu_book_outlined,
                tokens: tokens,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryCard(
                label: L10n.of(context).vocabularyDueToday,
                value: summary.due.toString(),
                icon: Icons.schedule_outlined,
                tokens: tokens,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryCard(
                label: L10n.of(context).vocabularyMastered,
                value: summary.mastered.toString(),
                icon: Icons.check_circle_outline,
                tokens: tokens,
              ),
            ),
          ],
        );
      },
      error: (_, __) => const SizedBox.shrink(),
      loading: () => const SizedBox.shrink(),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.tokens,
  });

  final String label;
  final String value;
  final IconData icon;
  final AnxEditorialTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tokens.accentPrimary),
          const SizedBox(height: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
          ),
        ],
      ),
    );
  }
}

class _EmptyVocabulary extends StatelessWidget {
  const _EmptyVocabulary({
    required this.dueOnly,
    required this.tokens,
  });

  final bool dueOnly;
  final AnxEditorialTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        border: Border.all(
          color: tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Center(
        child: Text(
          dueOnly
              ? L10n.of(context).vocabularyNoDueWords
              : L10n.of(context).vocabularyEmpty,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: tokens.textSecondary,
              ),
        ),
      ),
    );
  }
}

class _VocabularyFlashcardDeck extends StatelessWidget {
  const _VocabularyFlashcardDeck({
    super.key,
    required this.items,
    required this.index,
    required this.revealed,
    required this.tokens,
    required this.isZh,
    required this.onToggleReveal,
    required this.onPrev,
    required this.onNext,
    required this.onHard,
    required this.onFamiliar,
    required this.onMastered,
  });

  final List<VocabularyItem> items;
  final int index;
  final bool revealed;
  final AnxEditorialTokens tokens;
  final bool isZh;
  final VoidCallback onToggleReveal;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final ValueChanged<VocabularyItem> onHard;
  final ValueChanged<VocabularyItem> onFamiliar;
  final ValueChanged<VocabularyItem> onMastered;

  @override
  Widget build(BuildContext context) {
    final item = items[index];
    final definition = _preferredDefinition(context, item);
    final isEInk = tokens.isEInk;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        border: Border.all(
          color: isEInk ? Colors.black : tokens.borderHairline,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${index + 1} / ${items.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: tokens.accentPrimary,
                ),
              ),
              const SizedBox(width: 8),
              _FamiliarityChip(item: item),
              const Spacer(),
              IconButton(
                constraints: BoxConstraints(
                  minWidth: tokens.minTapTarget,
                  minHeight: tokens.minTapTarget,
                ),
                onPressed: onPrev,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                constraints: BoxConstraints(
                  minWidth: tokens.minTapTarget,
                  minHeight: tokens.minTapTarget,
                ),
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(tokens.innerCardRadius),
            splashFactory: isEInk ? NoSplash.splashFactory : null,
            onTap: onToggleReveal,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          item.word,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      if (_present(item.partOfSpeech)) ...[
                        const SizedBox(width: 8),
                        _Pill(label: item.partOfSpeech!),
                      ],
                    ],
                  ),
                  if (_present(item.phonetic)) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          item.phonetic!,
                          style: TextStyle(
                            fontSize: 14,
                            color: tokens.accentPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        _PronunciationButton(item: item),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    item.sourceSentence,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!revealed)
            FilledButton.tonal(
              key: const ValueKey('vocabulary-flashcard-reveal-btn'),
              style: FilledButton.styleFrom(
                minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget),
                backgroundColor: isEInk ? Colors.white : null,
                foregroundColor: isEInk ? Colors.black : null,
                side: isEInk
                    ? const BorderSide(color: Colors.black, width: 1.5)
                    : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.innerCardRadius),
                ),
              ),
              onPressed: onToggleReveal,
              child: Text(isZh ? '显示释义' : 'Show Answer'),
            )
          else ...[
            Divider(color: tokens.borderHairline, height: 24),
            Text(
              definition,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.45,
                color: tokens.textPrimary,
              ),
            ),
            if (_present(item.sourceSentenceTranslation)) ...[
              const SizedBox(height: 8),
              Text(
                item.sourceSentenceTranslation!.trim(),
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: tokens.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget),
                  ),
                  onPressed: () => onHard(item),
                  icon: const Icon(Icons.refresh_outlined),
                  label: Text(L10n.of(context).vocabularyHard),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget),
                  ),
                  onPressed: () => onFamiliar(item),
                  icon: const Icon(Icons.check_outlined),
                  label: Text(L10n.of(context).vocabularyFamiliar),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget),
                  ),
                  onPressed: () => onMastered(item),
                  icon: const Icon(Icons.done_all_outlined),
                  label: Text(L10n.of(context).vocabularyMarkMastered),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VocabularyCardFlow extends StatelessWidget {
  const _VocabularyCardFlow({
    required this.items,
    required this.expandedIds,
    required this.onToggle,
    required this.onHard,
    required this.onFamiliar,
    required this.onMastered,
    required this.onRemove,
  });

  final List<VocabularyItem> items;
  final Set<String> expandedIds;
  final ValueChanged<String> onToggle;
  final ValueChanged<VocabularyItem> onHard;
  final ValueChanged<VocabularyItem> onFamiliar;
  final ValueChanged<VocabularyItem> onMastered;
  final ValueChanged<VocabularyItem> onRemove;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnCount = _columnCountForWidth(constraints.maxWidth);
        final buckets = List.generate(columnCount, (_) => <VocabularyItem>[]);
        for (var i = 0; i < items.length; i++) {
          buckets[i % columnCount].add(items[i]);
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < buckets.length; index++) ...[
              if (index > 0) const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (final item in buckets[index])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _VocabularyCard(
                          item: item,
                          isExpanded: expandedIds.contains(item.id),
                          onToggle: () => onToggle(item.id),
                          onHard: () => onHard(item),
                          onFamiliar: () => onFamiliar(item),
                          onMastered: () => onMastered(item),
                          onRemove: () => onRemove(item),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  int _columnCountForWidth(double width) {
    if (width >= 1040) return 3;
    if (width >= 680) return 2;
    return 1;
  }
}

class _VocabularyCard extends StatelessWidget {
  const _VocabularyCard({
    required this.item,
    required this.isExpanded,
    required this.onToggle,
    required this.onHard,
    required this.onFamiliar,
    required this.onMastered,
    required this.onRemove,
  });

  final VocabularyItem item;
  final bool isExpanded;
  final VoidCallback onToggle;
  final VoidCallback onHard;
  final VoidCallback onFamiliar;
  final VoidCallback onMastered;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final definition = _preferredDefinition(context, item);

    return Container(
      decoration: BoxDecoration(
        color: isExpanded && !isEInk
            ? tokens.accentPrimary.withValues(alpha: 0.08)
            : tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        border: Border.all(
          color: isExpanded ? tokens.accentPrimary : tokens.borderHairline,
          width: isEInk && isExpanded ? 2.0 : tokens.borderWidth,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        splashFactory: isEInk ? NoSplash.splashFactory : null,
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: AnimatedSize(
            duration: isEInk ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _VocabularyCardHeader(
                  item: item,
                  isExpanded: isExpanded,
                  definition: definition,
                ),
                const SizedBox(height: 10),
                Text(
                  item.sourceSentence,
                  maxLines: isExpanded ? 6 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _FamiliarityChip(item: item),
                    _MetaChip(
                      icon: Icons.event_available_outlined,
                      label: _formatNextReview(context, item),
                    ),
                  ],
                ),
                if (isExpanded) ...[
                  const Divider(height: 24),
                  _VocabularyExpandedDetails(item: item),
                  const SizedBox(height: 12),
                  _VocabularyActions(
                    onHard: onHard,
                    onFamiliar: onFamiliar,
                    onMastered: onMastered,
                    onRemove: onRemove,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VocabularyCardHeader extends StatelessWidget {
  const _VocabularyCardHeader({
    required this.item,
    required this.isExpanded,
    required this.definition,
  });

  final VocabularyItem item;
  final bool isExpanded;
  final String definition;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    item.word,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                  if (_present(item.partOfSpeech))
                    _Pill(label: item.partOfSpeech!),
                ],
              ),
              if (_present(item.phonetic)) ...[
                const SizedBox(height: 4),
                Text(
                  item.phonetic!,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontFeatures: const [],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                definition,
                maxLines: isExpanded ? 8 : 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(
          isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          color: colorScheme.primary,
        ),
      ],
    );
  }
}

class _VocabularyExpandedDetails extends StatelessWidget {
  const _VocabularyExpandedDetails({required this.item});

  final VocabularyItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DetailBlock(
          icon: Icons.record_voice_over_outlined,
          title: l10n.vocabularyPronunciation,
          body: _present(item.phonetic) ? item.phonetic! : '-',
          trailing: _PronunciationButton(item: item),
        ),
        _DetailBlock(
          icon: Icons.auto_stories_outlined,
          title: l10n.vocabularyContextSentence,
          body: item.sourceSentence,
        ),
        _DetailBlock(
          icon: Icons.translate_outlined,
          title: l10n.vocabularySentenceTranslation,
          body: _textOrFallback(
            item.sourceSentenceTranslation,
            l10n.vocabularyNoTranslation,
          ),
        ),
        _DetailBlock(
          icon: Icons.psychology_alt_outlined,
          title: l10n.vocabularyContextMeaning,
          body: _preferredDefinition(context, item),
        ),
        _DetailBlock(
          icon: Icons.format_quote_outlined,
          title: l10n.vocabularyExamples,
          body: _exampleText(context, item),
        ),
        _LearningStatusBlock(item: item),
        _SourceBlock(item: item),
      ],
    );
  }

  String _exampleText(BuildContext context, VocabularyItem item) {
    final sentence = _textOrFallback(
      item.exampleSentence,
      L10n.of(context).vocabularyNoExample,
    );
    if (!_present(item.exampleTranslation)) {
      return sentence;
    }
    return '$sentence\n${item.exampleTranslation}';
  }
}

class _LearningStatusBlock extends StatelessWidget {
  const _LearningStatusBlock({required this.item});

  final VocabularyItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final lines = [
      '${l10n.vocabularyLearningStatus}: ${_familiarityLabel(context, item)}',
      '${l10n.vocabularyReviewStage}: ${item.reviewStage}',
      '${l10n.vocabularyCorrectWrong}: ${item.correctCount}/${item.wrongCount}',
      '${l10n.vocabularyDueReview}: ${_formatNextReview(context, item)}',
      if (item.lastReviewedAt != null)
        '${l10n.vocabularyLastReviewed}: ${_formatDate(item.lastReviewedAt!)}',
    ];

    return _DetailBlock(
      icon: Icons.insights_outlined,
      title: l10n.vocabularyLearningStatus,
      body: lines.join('\n'),
    );
  }
}

class _SourceBlock extends StatelessWidget {
  const _SourceBlock({required this.item});

  final VocabularyItem item;

  @override
  Widget build(BuildContext context) {
    final sourceLines = [
      if (_present(item.bookTitle)) item.bookTitle!,
      if (_present(item.chapterTitle)) item.chapterTitle!,
      if (_present(item.position)) item.position!,
    ];

    if (sourceLines.isEmpty) {
      return const SizedBox.shrink();
    }

    return _DetailBlock(
      icon: Icons.book_outlined,
      title: L10n.of(context).vocabularySource,
      body: sourceLines.join('\n'),
    );
  }
}

class _DetailBlock extends StatelessWidget {
  const _DetailBlock({
    required this.icon,
    required this.title,
    required this.body,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.bgSubtle,
          borderRadius: BorderRadius.circular(tokens.innerCardRadius),
          border: tokens.isEInk
              ? Border.all(color: Colors.black, width: 1.0)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: tokens.accentPrimary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: tokens.accentPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _PronunciationButton extends StatelessWidget {
  const _PronunciationButton({required this.item});

  final VocabularyItem item;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.volume_up_outlined, size: 18),
      visualDensity: VisualDensity.compact,
      splashRadius: 18,
      tooltip: L10n.of(context).vocabularyPronunciation,
      onPressed: () async {
        try {
          await PronunciationPlayer().play(
            text: item.word,
            audioUrl: item.audioUrl,
          );
        } catch (_) {
          if (context.mounted) {
            AnxToast.show(L10n.of(context).commonFailed);
          }
        }
      },
    );
  }
}

class _VocabularyActions extends StatelessWidget {
  const _VocabularyActions({
    required this.onHard,
    required this.onFamiliar,
    required this.onMastered,
    required this.onRemove,
  });

  final VoidCallback onHard;
  final VoidCallback onFamiliar;
  final VoidCallback onMastered;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: onHard,
          icon: const Icon(Icons.refresh_outlined),
          label: Text(L10n.of(context).vocabularyHard),
        ),
        FilledButton.tonalIcon(
          onPressed: onFamiliar,
          icon: const Icon(Icons.check_outlined),
          label: Text(L10n.of(context).vocabularyFamiliar),
        ),
        FilledButton.icon(
          onPressed: onMastered,
          icon: const Icon(Icons.done_all_outlined),
          label: Text(L10n.of(context).vocabularyMarkMastered),
        ),
        TextButton.icon(
          onPressed: onRemove,
          icon: const Icon(Icons.delete_outline),
          label: Text(L10n.of(context).vocabularyRemove),
        ),
      ],
    );
  }
}

class _FamiliarityChip extends StatelessWidget {
  const _FamiliarityChip({required this.item});

  final VocabularyItem item;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (item.familiarity) {
      VocabularyFamiliarity.newWord => (
          L10n.of(context).vocabularyNewWord,
          Icons.fiber_new_outlined,
        ),
      VocabularyFamiliarity.hard => (
          L10n.of(context).vocabularyHard,
          Icons.refresh_outlined,
        ),
      VocabularyFamiliarity.familiar => (
          L10n.of(context).vocabularyFamiliar,
          Icons.check_outlined,
        ),
      VocabularyFamiliarity.mastered => (
          L10n.of(context).vocabularyMastered,
          Icons.done_all_outlined,
        ),
    };

    return _MetaChip(icon: icon, label: label);
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 14),
      label: Text(label, overflow: TextOverflow.ellipsis),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}

String _preferredDefinition(BuildContext context, VocabularyItem item) {
  return _textOrFallback(
    item.contextualDefinition ?? item.definitionCn ?? item.definitionEn,
    L10n.of(context).vocabularyNoDefinition,
  );
}

String _textOrFallback(String? text, String fallback) {
  return _present(text) ? text!.trim() : fallback;
}

bool _present(String? text) => text != null && text.trim().isNotEmpty;

String _formatNextReview(BuildContext context, VocabularyItem item) {
  if (item.isMastered) {
    return L10n.of(context).vocabularyMastered;
  }

  final now = DateTime.now();
  final difference = item.nextReviewAt.difference(now);
  if (difference.inMinutes <= 0) {
    return L10n.of(context).vocabularyReviewNow;
  }
  if (difference.inHours < 24) {
    return L10n.of(context).vocabularyReviewInHours(difference.inHours + 1);
  }
  return L10n.of(context).vocabularyReviewInDays(difference.inDays + 1);
}

String _familiarityLabel(BuildContext context, VocabularyItem item) {
  return switch (item.familiarity) {
    VocabularyFamiliarity.newWord => L10n.of(context).vocabularyNewWord,
    VocabularyFamiliarity.hard => L10n.of(context).vocabularyHard,
    VocabularyFamiliarity.familiar => L10n.of(context).vocabularyFamiliar,
    VocabularyFamiliarity.mastered => L10n.of(context).vocabularyMastered,
  };
}

bool _isChineseLocale(BuildContext context) {
  return L10n.of(context).localeName.startsWith('zh');
}

String _vocabularyWebdavTitle(BuildContext context) {
  return _isChineseLocale(context) ? 'WebDAV 备份与同步' : 'WebDAV Backup & Sync';
}

String _vocabularyWebdavEnabledTip(BuildContext context) {
  return _isChineseLocale(context)
      ? '仅同步单词本数据。备份会覆盖云端单词本；同步会下载云端单词并按更新时间合并后回传。'
      : 'Syncs vocabulary data only. Backup overwrites the cloud vocabulary; Sync downloads remote words, merges by update time, then uploads the merged copy.';
}

String _vocabularyWebdavDisabledTip(BuildContext context) {
  return _isChineseLocale(context)
      ? '请先在同步设置中配置并启用 WebDAV。单词本关闭时此功能不可用。'
      : 'Configure and enable WebDAV in Sync settings first. This is unavailable when Vocabulary is disabled.';
}

String _vocabularyBackupAction(BuildContext context) {
  return _isChineseLocale(context) ? '备份到 WebDAV' : 'Back up to WebDAV';
}

String _vocabularyBackingUp(BuildContext context) {
  return _isChineseLocale(context) ? '备份中...' : 'Backing up...';
}

String Function(int count) _vocabularyBackupSuccessMessage(
  BuildContext context,
) {
  final isChinese = _isChineseLocale(context);
  return (count) => isChinese
      ? '单词本已备份到 WebDAV，共 $count 个单词'
      : 'Vocabulary backed up to WebDAV: $count words';
}

String Function(int changed, int total) _vocabularySyncSuccessMessage(
  BuildContext context,
) {
  final isChinese = _isChineseLocale(context);
  return (changed, total) => isChinese
      ? '单词本同步完成，更新 $changed 个，共 $total 个单词'
      : 'Vocabulary sync complete: $changed updated, $total words total';
}

String _vocabularyBackupFailedPrefix(BuildContext context) {
  return _isChineseLocale(context) ? '单词本备份失败' : 'Vocabulary backup failed';
}

String _vocabularySyncFailedPrefix(BuildContext context) {
  return _isChineseLocale(context) ? '单词本同步失败' : 'Vocabulary sync failed';
}

String _friendlySyncError(BuildContext context, Object error) {
  final l10n = L10n.of(context);
  final message =
      error is VocabularyWebdavSyncException ? error.message : error.toString();

  return switch (message) {
    'Vocabulary is disabled' => _isChineseLocale(context)
        ? '请先在「首页与书架显示」设置中开启单词本功能'
        : 'Enable Vocabulary in Home & Bookshelf settings first',
    'WebDAV is not enabled' => l10n.webdavWebdavNotEnabled,
    'Wi-Fi is required' => l10n.webdavOnlyWifi,
    'Please set WebDAV information first' => l10n.webdavSetInfoFirst,
    _ => message,
  };
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  return '${local.year}-${_twoDigits(local.month)}-${_twoDigits(local.day)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
