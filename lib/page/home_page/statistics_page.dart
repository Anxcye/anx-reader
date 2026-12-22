import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/enums/chart_mode.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/providers/statistic_data.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/utils/date/week_of_year.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/common/container/outlined_container.dart';
import 'package:anx_reader/widgets/hint/hint_banner.dart';
import 'package:anx_reader/widgets/statistic/statistic_card.dart';
import 'package:anx_reader/widgets/statistic/statistics_dashboard_title.dart';
import 'package:anx_reader/widgets/statistic/statistics_dashboard.dart';
import 'package:anx_reader/widgets/tips/statistic_tips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

class StatisticPage extends StatefulWidget {
  const StatisticPage({super.key, this.controller});

  final ScrollController? controller;

  @override
  State<StatisticPage> createState() => _StatisticPageState();
}

class _StatisticPageState extends State<StatisticPage> {
  int totalNumberOfBook = 0;
  int totalNumberOfDate = 0;
  int totalNumberOfNotes = 0;
  late final bool _ownsController = widget.controller == null;
  late final ScrollController _scrollController =
      widget.controller ?? ScrollController();

  void setNumbers() async {
    final numberOfBook = await readingTimeDao.selectTotalNumberOfBook();
    final numberOfDate = await readingTimeDao.selectTotalNumberOfDate();
    final numberOfNotes = await readingTimeDao.selectTotalNumberOfNotes();
    if (!mounted) return;
    setState(() {
      totalNumberOfBook = numberOfBook;
      totalNumberOfDate = numberOfDate;
      totalNumberOfNotes = numberOfNotes;
    });
  }

  @override
  void initState() {
    setNumbers();
    super.initState();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    return Scaffold(
      backgroundColor: tokens.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            children: [
              StatisticsDashboardTitle(),
              Padding(
                key: const ValueKey('statistics-summary-strip'),
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                child: Row(
                  children: [
                    _StatSummaryTile(
                      label: isZh ? '在读/已读书籍' : 'Books Read',
                      value: '$totalNumberOfBook',
                      tokens: tokens,
                    ),
                    const SizedBox(width: 8),
                    _StatSummaryTile(
                      label: isZh ? '累计阅读天数' : 'Reading Days',
                      value: '$totalNumberOfDate',
                      tokens: tokens,
                    ),
                    const SizedBox(width: 8),
                    _StatSummaryTile(
                      label: isZh ? '笔记划线总数' : 'Total Notes',
                      value: '$totalNumberOfNotes',
                      tokens: tokens,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth > 600) {
                      return Row(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  StatisticsDashboard(),
                                  const StatisticCard(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: ListView(
                              controller: _scrollController,
                              children: const [
                                DateBooks(),
                              ],
                            ),
                          ),
                        ],
                      );
                    } else {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ListView(
                                padding: const EdgeInsets.only(bottom: 80),
                                controller: _scrollController,
                                children: const [
                                  StatisticsDashboard(),
                                  StatisticCard(),
                                  SizedBox(height: 20),
                                  DateBooks(),
                                ]),
                          ),
                        ],
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DateBooks extends ConsumerStatefulWidget {
  const DateBooks({super.key});

  @override
  ConsumerState<DateBooks> createState() => _DateBooksState();
}

class _DateBooksState extends ConsumerState<DateBooks> {
  final TextStyle titleStyle = const TextStyle(
    fontSize: 30,
    fontFamily: 'SourceHanSerif',
    fontWeight: FontWeight.bold,
    overflow: TextOverflow.ellipsis,
  );

  List<int> deleteBookIds = [];

  @override
  void dispose() {
    super.dispose();
    if (deleteBookIds.isNotEmpty) {
      readingTimeDao.deleteReadingTimeByBookId(deleteBookIds);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statisticData = ref.watch(statisticDataProvider);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;

    Widget dragToDelete(Book book, int readingTime) {
      final bookId = book.id;
      return StatefulBuilder(builder: (context, localSetState) {
        if (deleteBookIds.contains(bookId)) {
          return OutlinedContainer(
            margin: const EdgeInsets.only(bottom: 10),
            height: 146,
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.delete,
                          size: 30,
                        ),
                        Text(
                          L10n.of(context).statisticDeletedRecords,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    FilledButton(
                        onPressed: () {
                          localSetState(() {
                            deleteBookIds.remove(bookId);
                          });
                        },
                        child: Text(L10n.of(context).commonUndo)),
                  ],
                ),
                const Spacer(),
                const Divider(),
                Row(
                  children: [
                    const Icon(Icons.info_outline, size: 18),
                    Text(L10n.of(context).statisticDeletedRecordsTips),
                  ],
                ),
              ],
            ),
          );
        }
        if (isEInk) {
          return BookStatisticItem(
            bookId: bookId,
            book: book,
            readingTime: readingTime,
            onDelete: () {
              localSetState(() {
                deleteBookIds.add(bookId);
              });
            },
          );
        }
        ActionPane actionPane = ActionPane(
          motion: const StretchMotion(),
          children: [
            SlidableAction(
              onPressed: (context) {
                localSetState(() {
                  deleteBookIds.add(bookId);
                });
              },
              icon: Icons.delete,
              label: L10n.of(context).commonDelete,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            ),
          ],
        );
        return Slidable(
          key: ValueKey(bookId),
          startActionPane: actionPane,
          endActionPane: actionPane,
          child: BookStatisticItem(
            bookId: bookId,
            book: book,
            readingTime: readingTime,
          ),
        );
      });
    }

    return statisticData.when(
      data: (data) {
        final title = data.isSelectingDay
            ? data.date.toString().substring(0, 10)
            : data.mode == ChartMode.week
                ? weekOfYear(data.date)
                : data.mode == ChartMode.month
                    ? '${data.date.year}.${data.date.month}'
                    : data.mode == ChartMode.year
                        ? data.date.year.toString()
                        : L10n.of(context).statisticAllTime;

        final books = data.bookReadingTime;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 10, right: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: titleStyle),
                ],
              ),
            ),
            if (books.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 50),
                child: StatisticsTips(),
              )
            else
              Column(
                children: [
                  if (!isEInk)
                    HintBanner(
                      icon: const Icon(Icons.swipe_left),
                      hintKey: HintKey.statisticsSwipeToDelete,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Text(L10n.of(context).statisticsSwipeToDeleteHint),
                    ),
                  ...books.map((bookMap) {
                    final book = bookMap.keys.first;
                    final readingTime = bookMap.values.first;
                    return dragToDelete(book, readingTime);
                  })
                ],
              ),
          ],
        );
      },
      loading: () => Center(
        child: isEInk
            ? const Text('Loading...', style: TextStyle(color: Colors.black))
            : const CircularProgressIndicator(),
      ),
      error: (error, stack) => Center(
        child: Text('Error: $error'),
      ),
    );
  }
}

class _StatSummaryTile extends StatelessWidget {
  const _StatSummaryTile({
    required this.label,
    required this.value,
    required this.tokens,
  });

  final String label;
  final String value;
  final AnxEditorialTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.accentPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookStatisticItem extends StatelessWidget {
  const BookStatisticItem({
    super.key,
    required this.bookId,
    required this.readingTime,
    this.book,
    this.onDelete,
  });

  final int bookId;
  final int readingTime;
  final Book? book;
  final VoidCallback? onDelete;
  final TextStyle bookTitleStyle = const TextStyle(
    fontSize: 20,
    fontFamily: 'SourceHanSerif',
    fontWeight: FontWeight.bold,
    overflow: TextOverflow.ellipsis,
  );
  final TextStyle bookAuthorStyle = const TextStyle(
    fontSize: 12,
    color: Colors.grey,
    overflow: TextOverflow.ellipsis,
  );
  final TextStyle bookReadingTimeStyle = const TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
  );

  Widget _buildCard(
    BuildContext context,
    Book resolvedBook,
    AnxEditorialTokens tokens,
    bool isEInk,
  ) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) => BookDetail(book: resolvedBook)));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10.0),
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          border: Border.all(
            color: tokens.borderHairline,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          children: [
            Hero(
                tag: resolvedBook.coverFullPath,
                child: BookCover(
                  book: resolvedBook,
                  height: 130,
                  width: 90,
                  radius: isEInk ? 0 : 12,
                )),
            const SizedBox(width: 15),
            Flexible(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            resolvedBook.title,
                            style: bookTitleStyle.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (onDelete != null)
                          IconButton(
                            key: ValueKey('stat-delete-book-${resolvedBook.id}'),
                            tooltip: L10n.of(context).commonDelete,
                            constraints: BoxConstraints(
                              minWidth: tokens.minTapTarget,
                              minHeight: tokens.minTapTarget,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onDelete,
                            icon: Icon(
                              Icons.delete_outline,
                              color: isEInk
                                  ? Colors.black
                                  : tokens.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            resolvedBook.author,
                            style: bookAuthorStyle.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          convertSeconds(readingTime),
                          textAlign: TextAlign.end,
                          style: bookReadingTimeStyle.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              isEInk ? 0 : 999,
                            ),
                            child: LinearProgressIndicator(
                              value: resolvedBook.readingPercentage,
                              backgroundColor: tokens.bgSubtle,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                  tokens.accentPrimary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${(resolvedBook.readingPercentage * 100).toInt()} %',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      ],
                    ),
                  ]),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    if (book != null) {
      return _buildCard(context, book!, tokens, isEInk);
    }
    return FutureBuilder<Book>(
      future: bookDao.selectBookById(bookId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (!snapshot.hasData) return const SizedBox.shrink();
          return _buildCard(context, snapshot.data!, tokens, isEInk);
        } else {
          return isEInk
              ? const Text('Loading...', style: TextStyle(color: Colors.black))
              : const CircularProgressIndicator();
        }
      },
    );
  }
}
