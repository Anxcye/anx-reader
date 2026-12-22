import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/home_page/notes_page.dart';
import 'package:anx_reader/page/reading_outcomes_page.dart';
import 'package:anx_reader/page/settings_page/vocabulary_page.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/widgets/ai/global_ai_sheet.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum KnowledgeHubTab { notes, vocabulary, outcomes }

/// Unified 2nd main tab housing Notes, Vocabulary, and Cross-book Reading
/// Outcomes under a minimal large-text tab switcher to avoid stacked segmented
/// controls.
class KnowledgeHubPage extends ConsumerStatefulWidget {
  const KnowledgeHubPage({
    super.key,
    this.controller,
    this.initialTab = KnowledgeHubTab.notes,
  });

  final ScrollController? controller;
  final KnowledgeHubTab initialTab;

  @override
  ConsumerState<KnowledgeHubPage> createState() => _KnowledgeHubPageState();
}

class _KnowledgeHubPageState extends ConsumerState<KnowledgeHubPage> {
  late KnowledgeHubTab _activeTab = widget.initialTab;
  late final Set<KnowledgeHubTab> _mountedTabs = {widget.initialTab};

  void _selectTab(KnowledgeHubTab tab) {
    setState(() {
      _activeTab = tab;
      _mountedTabs.add(tab);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final l10n = L10n.of(context);
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

    return Scaffold(
      backgroundColor: tokens.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopTabs(context, tokens, l10n, isZh: isZh),
            Expanded(
              child: IndexedStack(
                index: _activeTab.index,
                children: [
                  if (_mountedTabs.contains(KnowledgeHubTab.notes))
                    TickerMode(
                      enabled: _activeTab == KnowledgeHubTab.notes,
                      child: NotesPage(
                        controller: _activeTab == KnowledgeHubTab.notes
                            ? widget.controller
                            : null,
                        embeddedInHub: true,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  if (_mountedTabs.contains(KnowledgeHubTab.vocabulary))
                    TickerMode(
                      enabled: _activeTab == KnowledgeHubTab.vocabulary,
                      child: VocabularyPage(
                        controller: _activeTab == KnowledgeHubTab.vocabulary
                            ? widget.controller
                            : null,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  if (_mountedTabs.contains(KnowledgeHubTab.outcomes))
                    TickerMode(
                      enabled: _activeTab == KnowledgeHubTab.outcomes,
                      child: _CrossBookOutcomesView(
                        controller: _activeTab == KnowledgeHubTab.outcomes
                            ? widget.controller
                            : null,
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopTabs(
    BuildContext context,
    AnxEditorialTokens tokens,
    L10n l10n, {
    required bool isZh,
  }) {
    final items = <(KnowledgeHubTab, String)>[
      (KnowledgeHubTab.notes, l10n.navBarNotes),
      (KnowledgeHubTab.vocabulary, l10n.vocabularyTitle),
      (KnowledgeHubTab.outcomes, isZh ? '成果' : 'Outcomes'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 14),
                    _HubTitleTab(
                      key: ValueKey('knowledge-hub-tab-${items[i].$1.name}'),
                      label: items[i].$2,
                      selected: _activeTab == items[i].$1,
                      tokens: tokens,
                      onTap: () => _selectTab(items[i].$1),
                    ),
                  ],
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
          if (EnvVar.enableAIFeature && Prefs().bottomNavigatorShowAI)
            IconButton(
              key: const ValueKey('knowledge-hub-ai-btn'),
              constraints: BoxConstraints(
                minWidth: tokens.minTapTarget,
                minHeight: tokens.minTapTarget,
              ),
              tooltip: l10n.navBarAI,
              color: tokens.textPrimary,
              icon: const Icon(Icons.auto_awesome_outlined),
              onPressed: () => openGlobalAiProgressiveSheet(context),
            ),
        ],
      ),
    );
  }
}

class _HubTitleTab extends StatelessWidget {
  const _HubTitleTab({
    super.key,
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final AnxEditorialTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(tokens.isEInk ? 0 : 8),
          splashFactory: tokens.isEInk ? NoSplash.splashFactory : null,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: tokens.minTapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: selected ? 20 : 15,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      letterSpacing: selected ? -0.3 : 0,
                      color:
                          selected ? tokens.textPrimary : tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: 2.5,
                    width: selected ? 22 : 0,
                    decoration: BoxDecoration(
                      color:
                          selected ? tokens.accentPrimary : Colors.transparent,
                      borderRadius: BorderRadius.circular(tokens.isEInk ? 0 : 999),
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
}

class _CrossBookOutcomesView extends ConsumerWidget {
  const _CrossBookOutcomesView({this.controller});

  final ScrollController? controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AnxEditorialTokens.of(context);
    final booksAsync = ref.watch(bookListProvider);
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

    return booksAsync.when(
      loading: () => AppleNotesLoadingView(
        label: isZh ? '正在加载阅读成果…' : 'Loading reading outcomes…',
      ),
      error: (error, _) => AppleNotesEmptyState(
        icon: Icons.error_outline_rounded,
        title: isZh ? '加载书籍列表失败' : 'Failed to load books',
        subtitle: error.toString(),
      ),
      data: (groups) {
        final books = groups.expand((g) => g).toList(growable: false);
        if (books.isEmpty) {
          return AppleNotesEmptyState(
            icon: Icons.emoji_events_outlined,
            title: isZh ? '暂无书籍成果' : 'No reading outcomes yet',
            subtitle: isZh
                ? '在书架导入并开始阅读后，可在这里查看各书目标、知识卡与阅读归档。'
                : 'Import and read books from the bookshelf to view reading goals, knowledge cards, and archives.',
          );
        }

        final sorted = [...books]
          ..sort((a, b) => b.updateTime.compareTo(a.updateTime));

        return ListView.separated(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
          itemCount: sorted.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) => _BookOutcomeSummaryCard(
            book: sorted[index],
            tokens: tokens,
            isZh: isZh,
          ),
        );
      },
    );
  }
}

class _BookOutcomeSummaryCard extends StatelessWidget {
  const _BookOutcomeSummaryCard({
    required this.book,
    required this.tokens,
    required this.isZh,
  });

  final Book book;
  final AnxEditorialTokens tokens;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    final pct = (book.readingPercentage * 100).clamp(0, 100).toStringAsFixed(1);
    return AppleNoteSurfaceCard(
      onTap: () => Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => ReadingOutcomesPage(book: book),
        ),
      ),
      child: Row(
        children: [
          BookCover(
            book: book,
            width: 44,
            height: 62,
            radius: tokens.isEInk ? 0 : 6,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  book.author.trim().isNotEmpty
                      ? book.author
                      : (isZh ? '未知作者' : 'Unknown author'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(tokens.isEInk ? 0 : 999),
                  child: LinearProgressIndicator(
                    value: book.readingPercentage.clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: tokens.bgSubtle,
                    color: tokens.accentPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Icon(
                Icons.chevron_right_rounded,
                color: tokens.textSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
