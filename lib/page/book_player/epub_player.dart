import 'dart:async';
import 'dart:ui';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/enums/page_turn_mode.dart';
import 'package:anx_reader/enums/translation_mode.dart';
import 'package:anx_reader/enums/writing_mode.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/book_style.dart';
import 'package:anx_reader/models/bookmark.dart';
import 'package:anx_reader/models/font_model.dart';
import 'package:anx_reader/models/read_theme.dart';
import 'package:anx_reader/models/reading_rules.dart';
import 'package:anx_reader/models/search_result_model.dart';
import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/page/book_player/reading_info_bar.dart';
import 'package:anx_reader/page/home_page.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/book_toc.dart';
import 'package:anx_reader/providers/bookmark.dart';
import 'package:anx_reader/providers/chapter_content_bridge.dart';
import 'package:anx_reader/providers/current_reading.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/providers/toc_search.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_sentence.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/service/tts/tts_playback_coordinator.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';
import 'package:anx_reader/service/tts/webview_tts_text_source.dart';
import 'package:anx_reader/utils/coordinates_to_part.dart';
import 'package:anx_reader/utils/js/convert_dart_color_to_js.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/webView/epub_webview.dart';
import 'package:anx_reader/utils/webView/epub_webview_controller.dart';
import 'package:anx_reader/utils/webView/gererate_url.dart';
import 'package:anx_reader/utils/webView/webview_console_message.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/context_menu/context_menu.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/diagram.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/types_and_icons.dart';
import 'package:anx_reader/widgets/reading_page/style_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:url_launcher/url_launcher.dart';

class EpubPlayer extends ConsumerStatefulWidget {
  final Book book;
  final String? cfi;
  final Function showOrHideAppBarAndBottomBar;
  final Function onLoadEnd;
  final List<ReadTheme> initialThemes;
  final Function updateParent;

  const EpubPlayer({
    super.key,
    required this.showOrHideAppBarAndBottomBar,
    required this.book,
    this.cfi,
    required this.onLoadEnd,
    required this.initialThemes,
    required this.updateParent,
  });

  @override
  ConsumerState<EpubPlayer> createState() => EpubPlayerState();
}

class EpubPlayerState extends ConsumerState<EpubPlayer>
    with TickerProviderStateMixin {
  late EpubWebViewController webViewController;
  TypedReaderBridge? _bridge;
  TypedReaderBridge? get readerBridge => _bridge;
  late ContextMenu contextMenu;
  String cfi = '';
  double percentage = 0.0;
  String chapterTitle = '';
  String chapterHref = '';
  int chapterCurrentPage = 0;
  int chapterTotalPages = 0;
  OverlayEntry? contextMenuEntry;
  AnimationController? _animationController;
  Animation<double>? _animation;
  bool showHistory = false;
  bool canGoBack = false;
  bool canGoForward = false;
  late Book book;
  String? backgroundColor;
  String? textColor;
  Timer? styleTimer;
  Timer? _translationTimer;
  int _searchGeneration = 0;
  String bookmarkCfi = '';
  bool bookmarkExists = false;
  WritingModeEnum writingMode = WritingModeEnum.horizontalTb;
  String? _lastSelectionContextText;
  bool _selectionClearLocked = false;
  bool _selectionClearPending = false;
  Object? _ttsHighlightSinkToken;

  // Scroll wheel debounce
  Timer? _scrollDebounceTimer;
  double _accumulatedScrollDelta = 0;
  static const double _scrollThreshold = 50.0;

  // to know anytime if we are on top of navigation stack
  bool get _isTopOfNavigationStack =>
      ModalRoute.of(context)?.isCurrent ?? false;

  bool _isCurrentBridge(TypedReaderBridge bridge) =>
      mounted && !bridge.isDisposed && identical(_bridge, bridge);

  void _send(Future<void>? operation) {
    if (operation == null) return;
    unawaited(
      operation.catchError((Object error, StackTrace stackTrace) {
        if (error is! ReaderBridgeDisposedException && mounted) {
          // Never include raw JavaScript source or selected book text in logs.
          AnxLog.warning('Reader command failed: ${error.runtimeType}');
        }
      }),
    );
  }

  void _pauseTtsFollowingIfActive() {
    final state = TtsHandler().ttsStateNotifier.value;
    if (state == TtsStateEnum.playing || state == TtsStateEnum.paused) {
      TtsPlaybackCoordinator.instance.pauseFollowing();
    }
  }

  void prevPage() {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.prevPage());
  }

  void nextPage() {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.nextPage());
  }

  void prevChapter() {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.prevSection());
  }

  void nextChapter() {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.nextSection());
  }

  void setTranslationMode(TranslationModeEnum mode) {
    _send(_bridge?.setTranslationMode(mode.code));
  }

  Future<void> goToPercentage(double value) async {
    _pauseTtsFollowingIfActive();
    await _bridge?.goToPercentage(value);
  }

  void setSelectionClearLocked(bool locked) {
    _selectionClearLocked = locked;
    if (!locked && _selectionClearPending) {
      _selectionClearPending = false;
      _lastSelectionContextText = null;
      removeOverlay();
      restoreReaderFocus();
    }
  }

  void restoreReaderFocus() {
    // CEF may still hold GTK/browser focus after a page click dismissed the
    // menu; release it so arrow keys reach Flutter again.
    _send(_bridge?.setBrowserFocus(false));
    _send(_bridge?.resetClickSuppress());
    readingPageKey.currentState?.requestReaderFocus();
  }

  void changeTheme(ReadTheme readTheme) {
    textColor = readTheme.textColor;
    backgroundColor = readTheme.backgroundColor;

    String bc = convertDartColorToJs(readTheme.backgroundColor);
    String tc = convertDartColorToJs(readTheme.textColor);

    _send(
      _bridge?.changeStyle({'backgroundColor': '#$bc', 'fontColor': '#$tc'}),
    );
  }

  void changeStyle(BookStyle? bookStyle) {
    styleTimer?.cancel();
    String bgimgUrl = Prefs().bgimg.getEffectiveUrl(
          isDarkMode: isDarkMode,
          autoAdjust: Prefs().autoAdjustReadingTheme,
        );

    final bridge = _bridge;
    styleTimer = Timer(const Duration(milliseconds: 300), () {
      if (bridge == null || !_isCurrentBridge(bridge)) return;
      BookStyle style = bookStyle ?? Prefs().bookStyle;
      _send(
        bridge.changeStyle({
          'fontSize': style.fontSize,
          'spacing': style.lineHeight,
          'fontWeight': style.fontWeight,
          'paragraphSpacing': style.paragraphSpacing,
          'topMargin': style.topMargin,
          'bottomMargin': style.bottomMargin,
          'sideMargin': style.sideMargin,
          'letterSpacing': style.letterSpacing,
          'textIndent': style.indent,
          'maxColumnCount': style.maxColumnCount,
          'columnThreshold': style.columnThreshold,
          'writingMode': Prefs().writingMode.code,
          'textAlign': Prefs().textAlignment.code,
          'backgroundImage': bgimgUrl,
          'bgimgBlur': Prefs().bgimg.blur,
          'bgimgOpacity': Prefs().bgimg.opacity,
          'bgimgFit': Prefs().bgimgFit.code,
          'customCSS': Prefs().customCSS,
          'customCSSEnabled': Prefs().customCSSEnabled,
          'useBookStyles': Prefs().useBookStyles,
          'headingFontSize': style.headingFontSize,
          'codeHighlightTheme': Prefs().codeHighlightTheme.code,
        }),
      );
    });
  }

  void changeBgimgEffect() {
    if (!mounted) return;
    final bgimg = Prefs().bgimg;
    final bgimgUrl = bgimg.getEffectiveUrl(
      isDarkMode: isDarkMode,
      autoAdjust: Prefs().autoAdjustReadingTheme,
    );
    _send(
      _bridge?.changeStyle({
        'backgroundImage': bgimgUrl,
        'bgimgBlur': bgimg.blur,
        'bgimgOpacity': bgimg.opacity,
        'bgimgFit': Prefs().bgimgFit.code,
      }),
    );
  }

  void changeReadingRules(ReadingRules readingRules) {
    _send(
      _bridge?.changeReadingRules(
        convertChineseMode: readingRules.convertChineseMode.name,
        bionicReadingMode: readingRules.bionicReading,
      ),
    );
  }

  void changeFont(FontModel font) {
    _send(_bridge?.changeStyle({'fontName': font.name, 'fontPath': font.path}));
  }

  void changePageTurnStyle(PageTurn pageTurnStyle) {
    _send(_bridge?.changeStyle({'pageTurnStyle': pageTurnStyle.name}));
  }

  void goToHref(String href) {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.goToHref(href));
  }

  void goToCfi(String cfi) {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.goToCfi(cfi));
  }

  void addAnnotation(BookNote bookNote) {
    _send(
      _bridge?.addAnnotation(
        id: bookNote.id,
        type: bookNote.type,
        cfi: bookNote.cfi,
        color: '#${bookNote.color}',
        note: bookNote.content,
      ),
    );
  }

  void addBookmark(BookmarkModel bookmark) {
    _send(
      _bridge?.addAnnotation(
        id: bookmark.id,
        type: 'bookmark',
        cfi: bookmark.cfi,
        color: '#000000',
        note: 'None',
      ),
    );
  }

  void addBookmarkHere() {
    _send(_bridge?.addBookmarkHere());
  }

  void removeAnnotation(String cfi) => _send(_bridge?.removeAnnotation(cfi));

  void clearSearch() {
    _searchGeneration++;
    ref.read(tocSearchProvider.notifier).clear();
    _clearSearchHighlights();
  }

  void search(String text) {
    final sanitized = text.trim();
    if (sanitized.isEmpty) {
      clearSearch();
      return;
    }
    _send(_startReaderSearch(sanitized));
  }

  Future<void> runAiBookSearch(String keyword) => _startReaderSearch(keyword);

  Future<void> _startReaderSearch(String query) async {
    final bridge = _bridge;
    final generation = ++_searchGeneration;
    if (bridge == null || !_isCurrentBridge(bridge)) {
      throw const ReaderBridgeDisposedException('search');
    }
    final search = ref.read(tocSearchProvider.notifier);
    search.start(query);
    try {
      await bridge.clearSearch();
      if (!_isCurrentBridge(bridge) || generation != _searchGeneration) {
        throw const ReaderBridgeDisposedException('search');
      }
      await bridge.search(query);
    } catch (_) {
      if (_isCurrentBridge(bridge) && generation == _searchGeneration) {
        search.clear();
      }
      rethrow;
    }
  }

  void _clearSearchHighlights() {
    _send(_bridge?.clearSearch());
  }

  Future<void> initTts({String? fromCfi}) async {
    await _bridge?.initTts(fromCfi: fromCfi);
  }

  TtsBookContext buildTtsBookContext({String? initialCfiOverride}) {
    final override = initialCfiOverride?.trim();
    final effectiveCfi = (override != null && override.isNotEmpty)
        ? override
        : (cfi.isNotEmpty ? cfi : widget.book.lastReadPosition);
    return TtsBookContext(
      bookId: widget.book.id,
      title: widget.book.title,
      author: widget.book.author,
      coverFullPath: widget.book.coverFullPath,
      filePath: widget.book.fileFullPath,
      initialCfi: effectiveCfi,
      initialChapterTitle: chapterTitle,
      persistProgress: widget.cfi == null,
    );
  }

  void ttsStop() => _send(_bridge?.ttsStop());

  Future<String> ttsNext() async => await _bridge?.ttsNext() ?? '';

  Future<String> ttsPrev() async => await _bridge?.ttsPrev() ?? '';

  Future<String> ttsPrevSection() async =>
      await _bridge?.ttsPrevSection() ?? '';

  Future<String> ttsNextSection() async =>
      await _bridge?.ttsNextSection() ?? '';

  Future<String> ttsPrepare() async => await _bridge?.ttsPrepare() ?? '';

  Future<TtsSentence?> ttsCurrentDetail() async =>
      await _bridge?.ttsCurrentDetail();

  Future<List<TtsSentence>> ttsCollectDetails({
    required int count,
    bool includeCurrent = false,
    int offset = 1,
  }) async =>
      await _bridge?.ttsCollectDetails(
        count: count,
        includeCurrent: includeCurrent,
        offset: offset,
      ) ??
      const [];

  Future<void> ttsHighlightByCfi(String cfi) async {
    await _bridge?.ttsHighlightBestEffort(cfi);
  }

  Future<bool> isFootNoteOpen() async =>
      await _bridge?.isFootNoteOpen() ?? false;

  void backHistory() {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.backHistory());
  }

  void forwardHistory() {
    _pauseTtsFollowingIfActive();
    _send(_bridge?.forwardHistory());
  }

  void refreshToc() {
    _send(_bridge?.refreshToc());
  }

  Future<String> theChapterContent() async =>
      await _bridge?.theChapterContent() ?? '';

  Future<String> previousContent(int count) async =>
      await _bridge?.previousContent(count) ?? '';

  String _normalizeChapterContent(String? content, int? maxCharacters) {
    if (content == null || content.isEmpty) {
      return '';
    }
    final trimmed = content.trim();
    if (maxCharacters != null &&
        maxCharacters > 0 &&
        trimmed.length > maxCharacters) {
      return trimmed.substring(0, maxCharacters);
    }
    return trimmed;
  }

  void _registerChapterContentBridge(TypedReaderBridge bridge) {
    ref.read(chapterContentBridgeProvider.notifier).state =
        ChapterContentHandlers(
      fetchCurrentChapter: ({int? maxCharacters}) async {
        if (!_isCurrentBridge(bridge)) {
          throw const ReaderBridgeDisposedException('theChapterContent');
        }
        final value = await bridge.theChapterContent();
        if (!_isCurrentBridge(bridge)) {
          throw const ReaderBridgeDisposedException('theChapterContent');
        }
        return _normalizeChapterContent(value, maxCharacters);
      },
      fetchChapterByHref: (href, {int? maxCharacters}) async {
        if (!_isCurrentBridge(bridge)) {
          throw const ReaderBridgeDisposedException('getChapterContentByHref');
        }
        final value = await bridge.getChapterContentByHref(href);
        if (!_isCurrentBridge(bridge)) {
          throw const ReaderBridgeDisposedException('getChapterContentByHref');
        }
        return _normalizeChapterContent(value, maxCharacters);
      },
    );
  }

  Future<void> _handleExternalLink(
    dynamic rawLink,
    TypedReaderBridge bridge,
  ) async {
    String? normalizeExternalLink(dynamic raw) {
      if (raw == null) {
        return null;
      }
      if (raw is String && raw.trim().isNotEmpty) {
        return raw.trim();
      }
      if (raw is Map && raw['href'] is String) {
        final href = raw['href'].toString().trim();
        return href.isEmpty ? null : href;
      }
      return null;
    }

    final link = normalizeExternalLink(rawLink);
    if (!mounted || link == null) {
      return;
    }

    final uri = Uri.tryParse(link);
    if (uri == null || uri.scheme.isEmpty || uri.scheme == 'javascript') {
      AnxLog.warning('Ignored invalid external link: $link');
      return;
    }

    final shouldOpen = await showReaderDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = L10n.of(dialogContext);
        return ReaderDialog(
          title: Text(l10n.readingPageOpenExternalLinkTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.readingPageOpenExternalLinkMessage),
              const SizedBox(height: 8),
              SelectableText(link),
            ],
          ),
          actions: [
            ReaderDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              label: l10n.commonCancel,
            ),
            ReaderDialogAction(
              primary: true,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              label: l10n.readingPageOpenExternalLinkAction,
            ),
          ],
        );
      },
    );

    if (shouldOpen != true || !_isCurrentBridge(bridge)) {
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) {
      AnxLog.warning('Failed to open external link: $link');
    }
  }

  bool get _readerImageVisible =>
      readingPageKey.currentState?.isImageViewerOpen ?? false;

  void onClick(Map<String, dynamic> location) {
    if (_readerImageVisible) return;
    readingPageKey.currentState?.resetAwakeTimer();
    if (contextMenuEntry != null) {
      removeOverlay();
      return;
    }
    final x = location['x'];
    final y = location['y'];
    final part = coordinatesToPart(x, y);

    PageTurningType action;
    final pageTurnMode = PageTurnMode.fromCode(Prefs().pageTurnMode);

    if (pageTurnMode == PageTurnMode.simple) {
      // Use predefined page turning types
      final currentPageTurningType = Prefs().pageTurningType;
      final pageTurningType = pageTurningTypes[currentPageTurningType];
      action = pageTurningType[part];

      // Apply swap if enabled
      if (Prefs().swapPageTurnArea) {
        if (action == PageTurningType.prev) {
          action = PageTurningType.next;
        } else if (action == PageTurningType.next) {
          action = PageTurningType.prev;
        }
      }
    } else {
      // Use custom configuration
      final customConfig = Prefs().customPageTurnConfig;
      action = PageTurningType.values[customConfig[part]];
    }

    // Disable mouse/touch page turning when keyboard shortcuts are enabled
    if (Prefs().keyboardShortcutTurnPage) {
      // Only allow menu action, disable prev/next page turning
      if (action == PageTurningType.prev || action == PageTurningType.next) {
        return;
      }
    }

    switch (action) {
      case PageTurningType.prev:
        prevPage();
        break;
      case PageTurningType.next:
        nextPage();
        break;
      case PageTurningType.menu:
        widget.showOrHideAppBarAndBottomBar(true);
        break;
      case PageTurningType.none:
        break;
    }
  }

  Future<void> renderAnnotations(TypedReaderBridge bridge) async {
    if (!_isCurrentBridge(bridge)) return;
    final annotationList = await bookNoteDao.selectBookNotesByBookId(
      widget.book.id,
    );
    if (!_isCurrentBridge(bridge)) return;
    await bridge.renderAnnotations(
      annotationList.map((e) => e.toJson()).toList(),
    );
  }

  void getThemeColor() {
    if (Prefs().autoAdjustReadingTheme) {
      List<ReadTheme> themes = widget.initialThemes;
      final isDayMode =
          Theme.of(navigatorKey.currentContext!).brightness == Brightness.light;
      backgroundColor =
          isDayMode ? themes[0].backgroundColor : themes[1].backgroundColor;
      textColor = isDayMode ? themes[0].textColor : themes[1].textColor;
    } else {
      backgroundColor = Prefs().readTheme.backgroundColor;
      textColor = Prefs().readTheme.textColor;
    }
  }

  void setHandler(TypedReaderBridge bridge) {
    bridge.addJavaScriptHandler(
      handlerName: 'onLoadEnd',
      callback: (args) {
        _translationTimer?.cancel();
        _send(bridge.setTranslationMode(
            Prefs().getBookTranslationMode(widget.book.id).code));
        widget.onLoadEnd();
      },
    );

    bridge.addJavaScriptHandler(
      handlerName: 'onRelocated',
      callback: (args) {
        Map<String, dynamic> location = args[0];
        if (cfi == location['cfi']) return;
        if (!TtsPlaybackCoordinator.instance.isAutoNavigating) {
          _pauseTtsFollowingIfActive();
        }
        // if (chapterHref != location['chapterHref']) {
        //   refreshToc();
        // }
        setState(() {
          cfi = location['cfi'] ?? '';
          percentage =
              double.tryParse(location['percentage'].toString()) ?? 0.0;
          chapterTitle = location['chapterTitle'] ?? '';
          chapterHref = location['chapterHref'] ?? '';
          chapterCurrentPage = location['chapterCurrentPage'] ?? 0;
          chapterTotalPages = location['chapterTotalPages'] ?? 0;
          bookmarkExists = location['bookmark']['exists'] ?? false;
          bookmarkCfi = location['bookmark']['cfi'] ?? '';
          writingMode = WritingModeEnum.fromCode(location['writingMode'] ?? '');
        });
        ref.read(currentReadingProvider.notifier).update(
              cfi: cfi,
              percentage: percentage,
              chapterTitle: chapterTitle,
              chapterHref: chapterHref,
              chapterCurrentPage: chapterCurrentPage,
              chapterTotalPages: chapterTotalPages,
            );
        widget.updateParent();
        saveReadingProgress();
        readingPageKey.currentState?.resetAwakeTimer();
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onClick',
      callback: (args) {
        Map<String, dynamic> location = args[0];
        onClick(location);
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onExternalLink',
      callback: (args) async {
        if (_readerImageVisible) return;
        final payload = args.isNotEmpty ? args.first : null;
        await _handleExternalLink(payload, bridge);
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onSetToc',
      callback: (args) {
        List<dynamic> t = args[0];
        final toc = t.map((i) => TocItem.fromJson(i)).toList();
        ref.read(bookTocProvider.notifier).setToc(toc);
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onSelectionEnd',
      callback: (args) {
        if (_readerImageVisible) return;
        removeOverlay();
        Map<String, dynamic> location = args[0];
        String cfi = location['cfi'];
        String text = location['text'];
        bool footnote = location['footnote'];
        final rawContextText = location['contextText']?.toString();
        _lastSelectionContextText =
            (rawContextText?.trim().isEmpty ?? true) ? null : rawContextText;
        double left = (location['pos']['left'] as num).toDouble();
        double top = (location['pos']['top'] as num).toDouble();
        double right = (location['pos']['right'] as num).toDouble();
        double bottom = (location['pos']['bottom'] as num).toDouble();
        showContextMenu(
          context,
          left,
          top,
          right,
          bottom,
          text,
          cfi,
          null,
          footnote,
          writingMode.isVertical ? Axis.vertical : Axis.horizontal,
          contextText: _lastSelectionContextText,
        );
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onSelectionCleared',
      callback: (args) {
        if (_selectionClearLocked) {
          _selectionClearPending = true;
          return;
        }
        _lastSelectionContextText = null;
        removeOverlay();
        restoreReaderFocus();
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onAnnotationClick',
      callback: (args) {
        if (_readerImageVisible) return;
        Map<String, dynamic> annotation = args[0];

        if (annotation['annotation'] == null) {
          // Check if TTS is active and the click is on the currently read text
          final currentTtsState = TtsHandler().ttsStateNotifier.value;
          if (currentTtsState == TtsStateEnum.playing ||
              currentTtsState == TtsStateEnum.paused) {
            if (currentTtsState == TtsStateEnum.playing) {
              audioHandler.pause();
            } else {
              audioHandler.play();
            }
            return;
          }
        }

        int id = annotation['annotation']['id'];
        String cfi = annotation['annotation']['value'];
        String note = annotation['annotation']['note'];
        final rawContextText = annotation['contextText']?.toString();
        _lastSelectionContextText =
            (rawContextText?.trim().isEmpty ?? true) ? null : rawContextText;
        double left = (annotation['pos']['left'] as num).toDouble();
        double top = (annotation['pos']['top'] as num).toDouble();
        double right = (annotation['pos']['right'] as num).toDouble();
        double bottom = (annotation['pos']['bottom'] as num).toDouble();
        showContextMenu(
          context,
          left,
          top,
          right,
          bottom,
          note,
          cfi,
          id,
          false,
          writingMode.isVertical ? Axis.vertical : Axis.horizontal,
          contextText: _lastSelectionContextText,
        );
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onSearch',
      callback: (args) {
        Map<String, dynamic> search = args[0];
        setState(() {
          final tocSearch = ref.read(tocSearchProvider.notifier);
          if (search['process'] != null) {
            final progress = search['process'].toDouble();
            tocSearch.updateProgress(progress);
          } else {
            tocSearch.addResult(SearchResultModel.fromJson(search));
          }
        });
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'renderAnnotations',
      callback: (args) {
        _send(renderAnnotations(bridge));
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onBookmarksRestored',
      callback: (args) {
        if (!mounted || args.isEmpty || args[0] is! Map) return;
        final bookmark = args[0] as Map;
        if (bookmark['locationCfi'] != cfi) return;
        final exists = bookmark['exists'] == true;
        final restoredCfi = bookmark['cfi'];
        if (exists && restoredCfi is! String) return;
        setState(() {
          bookmarkExists = exists;
          bookmarkCfi = exists ? restoredCfi as String : '';
        });
        widget.updateParent();
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onPushState',
      callback: (args) {
        Map<String, dynamic> state = args[0];
        if (!mounted) return;
        setState(() {
          canGoBack = state['canGoBack'];
          canGoForward = state['canGoForward'];
          showHistory = canGoBack || canGoForward;
        });
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onImageClick',
      callback: (args) {
        if (!_isCurrentBridge(bridge) ||
            args.isEmpty ||
            args.first is! String) {
          return;
        }
        final image = args.first as String;
        final comma = image.indexOf(',');
        if (!image.startsWith('data:') ||
            comma < 0 ||
            !image.substring(0, comma).toLowerCase().endsWith(';base64')) {
          return;
        }
        final readingPage = context.findAncestorStateOfType<ReadingPageState>();
        if (readingPage?.openReaderImage(image) == true) {
          removeOverlay();
        }
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onFootnoteClose',
      callback: (args) {
        removeOverlay();
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'onPullUp',
      callback: (args) {
        widget.showOrHideAppBarAndBottomBar(true);
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'handleBookmark',
      callback: (args) async {
        Map<String, dynamic> detail = args[0]['detail'];
        bool remove = args[0]['remove'];
        final locationBeforeWrite = this.cfi;
        String cfi = detail['cfi'] ?? '';
        double percentage = double.parse(detail['percentage'].toString());
        String content = detail['content'];

        if (remove) {
          ref
              .read(bookmarkProvider(widget.book.id).notifier)
              .removeBookmark(cfi: cfi);
          bookmarkCfi = '';
          bookmarkExists = false;
        } else {
          BookmarkModel bookmark = await ref
              .read(BookmarkProvider(widget.book.id).notifier)
              .addBookmark(
                BookmarkModel(
                  bookId: widget.book.id,
                  cfi: cfi,
                  percentage: percentage,
                  content: content,
                  chapter: chapterTitle,
                  updateTime: DateTime.now(),
                  createTime: DateTime.now(),
                ),
              );
          if (!_isCurrentBridge(bridge)) return;
          addBookmark(bookmark);
          if (this.cfi != locationBeforeWrite) return;
          bookmarkCfi = cfi;
          bookmarkExists = true;
        }
        widget.updateParent();
        setState(() {});
      },
    );
    bridge.addJavaScriptHandler(
      handlerName: 'translateText',
      callback: (args) async {
        try {
          String text = args[0];
          final service = Prefs().fullTextTranslateService;
          final from = Prefs().fullTextTranslateFrom;
          final to = Prefs().fullTextTranslateTo;

          return await service.provider.translateTextOnly(
            text,
            from,
            to,
            isFullText: true,
          );
        } catch (e) {
          AnxLog.severe('Translation error: $e');
          return 'Translation error: $e';
        }
      },
    );
  }

  Future<void> onWebViewCreated(EpubWebViewController controller) async {
    if (!mounted) return;
    final bridge = TypedReaderBridge(controller);
    _translationTimer?.cancel();
    styleTimer?.cancel();
    if (_ttsHighlightSinkToken != null) {
      TtsPlaybackCoordinator.instance
          .detachHighlightSink(_ttsHighlightSinkToken!);
      _ttsHighlightSinkToken = null;
    }
    _bridge?.dispose();
    webViewController = controller;
    _bridge = bridge;
    setHandler(bridge);
    _registerChapterContentBridge(bridge);
    _ttsHighlightSinkToken = TtsPlaybackCoordinator.instance.attachHighlightSink(
      BridgeTtsHighlightSink(() => _isCurrentBridge(bridge) ? bridge : null),
      bookId: widget.book.id,
    );

    // Avoid letting debugging configuration delay bridge registration and race
    // a replacement WebView. Debug exposure behaviour is unchanged.
    if (AnxPlatform.isAndroid) {
      try {
        await InAppWebViewController.setWebContentsDebuggingEnabled(true);
      } catch (error) {
        AnxLog.warning(
          'Could not configure WebView debugging: ${error.runtimeType}',
        );
      }
    }
    if (!_isCurrentBridge(bridge)) return;

    _translationTimer = Timer(const Duration(milliseconds: 300), () {
      if (!_isCurrentBridge(bridge)) return;
      _send(
        bridge.setTranslationMode(
          Prefs().getBookTranslationMode(widget.book.id).code,
        ),
      );
    });
  }

  void removeOverlay() {
    _selectionClearLocked = false;
    _selectionClearPending = false;
    if (contextMenuEntry == null || contextMenuEntry?.mounted == false) return;
    contextMenuEntry?.remove();
    contextMenuEntry = null;
  }

  Future<void> _handlePointerEvents(PointerEvent event) async {
    final bridge = _bridge;
    if (bridge == null) return;
    try {
      if (await bridge.isFootNoteOpen()) return;
    } catch (_) {
      return;
    }
    if (!_isCurrentBridge(bridge) || Prefs().pageTurnStyle == PageTurn.scroll) {
      return;
    }
    // Disable scroll wheel page turning when keyboard shortcuts are enabled
    if (Prefs().keyboardShortcutTurnPage) {
      return;
    }
    if (event is PointerScrollEvent) {
      _accumulatedScrollDelta += event.scrollDelta.dy;

      _scrollDebounceTimer?.cancel();
      _scrollDebounceTimer = Timer(const Duration(milliseconds: 80), () {
        if (!_isCurrentBridge(bridge)) {
          _accumulatedScrollDelta = 0;
          return;
        }
        if (_accumulatedScrollDelta.abs() >= _scrollThreshold) {
          if (_accumulatedScrollDelta > 0) {
            nextPage();
          } else {
            prevPage();
          }
        }
        _accumulatedScrollDelta = 0;
      });
    }
  }

  @override
  void initState() {
    book = widget.book;
    getThemeColor();

    contextMenu = ContextMenu(
      settings: ContextMenuSettings(hideDefaultSystemContextMenuItems: true),
      onCreateContextMenu: (hitTestResult) async {
        // webViewController.execute("showContextMenu()");
      },
      onHideContextMenu: () {
        // removeOverlay();
      },
    );
    if (Prefs().openBookAnimation) {
      _animationController = AnimationController(
        duration: const Duration(milliseconds: 600),
        vsync: this,
      );
      _animation = Tween<double>(
        begin: 1.0,
        end: 0.0,
      ).animate(_animationController!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _animationController!.forward();
      });
    }
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  Future<void> saveReadingProgress() async {
    if (cfi == '' || widget.cfi != null) return;
    Book book = widget.book;
    book.lastReadPosition = cfi;
    book.readingPercentage = percentage;
    await bookDao.updateBook(book);
    if (mounted) {
      ref.read(bookListProvider.notifier).refresh();
    }
  }

  @override
  void dispose() {
    styleTimer?.cancel();
    _translationTimer?.cancel();
    _scrollDebounceTimer?.cancel();
    _animationController?.dispose();
    if (_ttsHighlightSinkToken != null) {
      TtsPlaybackCoordinator.instance
          .detachHighlightSink(_ttsHighlightSinkToken!);
      _ttsHighlightSinkToken = null;
    }
    _bridge?.dispose();
    saveReadingProgress();
    removeOverlay();
    super.dispose();
  }

  InAppWebViewSettings initialSettings = InAppWebViewSettings(
    supportZoom: false,
    transparentBackground: true,
    isInspectable: kDebugMode,
    useHybridComposition: true,
  );

  bool get isDarkMode =>
      Theme.of(navigatorKey.currentContext!).brightness == Brightness.dark;

  void changeReadingInfo() {
    setState(() {});
  }

  Widget _buildHistoryCapsule() {
    final l10n = L10n.of(context);
    final buttonColor = Color(int.parse('0x$textColor')).withAlpha(200);

    // Common button style for all history navigation buttons
    final buttonStyle = TextButton.styleFrom(
      minimumSize: const Size(0, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
    );

    // Helper method to create history navigation buttons
    Widget createHistoryButton(
      IconData icon,
      String label,
      VoidCallback onPressed,
    ) {
      return TextButton.icon(
        icon: Icon(icon, size: 18, color: buttonColor),
        label: Text(label, style: TextStyle(color: buttonColor, fontSize: 14)),
        onPressed: onPressed,
        style: buttonStyle,
      );
    }

    // Build buttons list
    final List<Widget> buttons = [];

    if (canGoBack) {
      buttons.add(
        createHistoryButton(Icons.arrow_back, l10n.historyBack, backHistory),
      );
    }

    buttons.add(
      createHistoryButton(
        Icons.close,
        l10n.historyClose,
        () => setState(() => showHistory = false),
      ),
    );

    if (canGoForward) {
      buttons.add(
        createHistoryButton(
          Icons.arrow_forward,
          l10n.historyForward,
          forwardHistory,
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 40),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
            child: Container(
              height: 32,
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainer
                    .withAlpha(123),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                  width: 0.5,
                ),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: buttons),
            ),
          ),
        ),
      ),
    );
  }

  Widget readingInfoWidget() {
    if (chapterCurrentPage == 0 && percentage == 0.0) return const SizedBox();

    return ReadingInfoBar(
      settings: Prefs().readingInfo,
      color: Color(int.parse('0x$textColor')),
      chapterTitle: chapterCurrentPage == 1 ? widget.book.title : chapterTitle,
      chapterPage: chapterCurrentPage,
      chapterPages: chapterTotalPages,
      bookProgress: percentage,
    );
  }

  Widget buildWebviewWithIOSWorkaround(
    BuildContext context,
    String url,
    String initialCfi,
  ) {
    final generatedUrl = generateUrl(
      url,
      initialCfi,
      backgroundColor: backgroundColor,
      textColor: textColor,
      isDarkMode: Theme.of(context).brightness == Brightness.dark,
    );

    final webView = EpubWebView(
      url: generatedUrl,
      webViewEnvironment: webViewEnvironment,
      initialSettings: initialSettings,
      contextMenu: contextMenu,
      onWebViewCreated: onWebViewCreated,
      onConsoleMessage: webviewConsoleMessage,
    );

    if (!AnxPlatform.isIOS) {
      return SizedBox.expand(child: webView);
    }

    return SizedBox.expand(
      child: Stack(
        children: [
          webView,
          Positioned.fill(
            child: PointerInterceptor(
              intercepting: !_isTopOfNavigationStack,
              debug: false,
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String uri = Uri.encodeComponent(widget.book.fileFullPath);
    String url = 'http://127.0.0.1:${Server().port}/book/$uri';
    String initialCfi = widget.cfi ?? widget.book.lastReadPosition;

    return Listener(
      onPointerSignal: (event) {
        _handlePointerEvents(event);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            buildWebviewWithIOSWorkaround(context, url, initialCfi),
            readingInfoWidget(),
            if (showHistory) _buildHistoryCapsule(),
            if (Prefs().openBookAnimation)
              SizedBox.expand(
                child: IgnorePointer(
                  ignoring: true,
                  child: FadeTransition(
                    opacity: _animation!,
                    child: BookCover(book: widget.book),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
