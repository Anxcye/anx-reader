import 'dart:async';
import 'dart:io';

import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/theme.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/enums/sync_trigger.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/current_reading_state.dart';
import 'package:anx_reader/page/home_page.dart';
import 'package:anx_reader/page/iap_page.dart';
import 'package:anx_reader/providers/ai_chat.dart';
import 'package:anx_reader/providers/chapter_content_bridge.dart';
import 'package:anx_reader/providers/current_reading.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/iap.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/toc_search.dart';
import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:anx_reader/service/md5_service.dart';
import 'package:anx_reader/utils/webView/anx_headless_webview.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/utils/import_book.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/utils/webView/gererate_url.dart';
import 'package:flutter/cupertino.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;

import 'book_player/book_player_server.dart';

final allowBookExtensions = ["epub", "mobi", "azw3", "fb2", "txt", "pdf"];
final _webViewMetadataLock = _MetadataAsyncLock();

/// Extracted book metadata normalized for [saveBook].
class ExtractedBookMetadata {
  const ExtractedBookMetadata({
    required this.title,
    required this.author,
    required this.description,
    required this.cover,
  });

  final String title;
  final String author;
  final String description;
  final String cover;
}

typedef WebViewMetadataExtractor = Future<ExtractedBookMetadata> Function(
  File file,
);

typedef BookMetadataSaver = Future<void> Function(
  File file,
  String title,
  String author,
  String description,
  String? md5,
  String cover, {
  Book? provideBook,
});

class _MetadataAsyncLock {
  Future<void> _pending = Future.value();

  Future<T> synchronized<T>(Future<T> Function() action) {
    final completer = Completer<void>();
    final previous = _pending;
    _pending = completer.future;
    return previous.then((_) => action()).whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
  }
}

/// import book list and **delete file**
void importBookList(List<File> fileList, BuildContext context, WidgetRef ref) {
  AnxLog.info('importBook fileList: ${fileList.toString()}');

  List<File> supportedFiles = fileList.where((file) {
    return allowBookExtensions
        .contains(file.path.split('.').last.toLowerCase());
  }).toList();

  List<File> unsupportedFiles = fileList.where((file) {
    return !allowBookExtensions
        .contains(file.path.split('.').last.toLowerCase());
  }).toList();

  _checkDuplicatesAndShowDialog(
    supportedFiles,
    unsupportedFiles,
    fileList,
    context,
    ref,
  );
}

void _checkDuplicatesAndShowDialog(
    List<File> supportedFiles,
    List<File> unsupportedFiles,
    List<File> fileList,
    BuildContext context,
    WidgetRef ref) async {
  try {
    final filePaths = supportedFiles.map((f) => f.path).toList();
    final checkResults = await withReaderLoading(
      context: context,
      label: L10n.of(context).md5Calculating,
      run: () => MD5Service.checkImportFiles(filePaths),
    );
    if (!context.mounted) return;
    List<File> duplicateFiles = [];
    List<File> uniqueFiles = [];
    Map<String, Book> duplicateInfo = {};

    for (int i = 0; i < supportedFiles.length; i++) {
      final file = supportedFiles[i];
      final result = checkResults[i];

      if (result.isDuplicate && result.duplicateBook != null) {
        duplicateFiles.add(file);
        duplicateInfo[file.path] = result.duplicateBook!;
      } else {
        uniqueFiles.add(file);
      }
    }

    _showImportDialog(
      uniqueFiles,
      duplicateFiles,
      duplicateInfo,
      unsupportedFiles,
      fileList,
      ref,
    );
  } catch (e) {
    if (!context.mounted) return;
    AnxLog.severe('MD5 check failed: $e');
    _showImportDialog(
      supportedFiles,
      [],
      {},
      unsupportedFiles,
      fileList,
      ref,
    );
  }
}

void _showImportDialog(
  List<File> uniqueFiles,
  List<File> duplicateFiles,
  Map<String, Book> duplicateInfo,
  List<File> unsupportedFiles,
  List<File> fileList,
  WidgetRef ref,
) {
  // delete unsupported files
  for (var file in unsupportedFiles) {
    file.deleteSync();
  }

  BuildContext context = navigatorKey.currentContext!;

  Widget bookItem(
    String filePath,
    Widget icon, {
    bool isDuplicate = false,
    String? duplicateTitle,
    String? errorMessage,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: icon,
            ),
            Expanded(
              child: Text(
                path.basename(filePath),
                style: TextStyle(
                  fontWeight: FontWeight.w300,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (errorMessage != null)
              IconButton(
                icon: const Icon(Icons.info_outline, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  showReaderDialog(
                    context: context,
                    builder: (context) => ReaderDialog(
                      title: Text(L10n.of(context).commonError),
                      content: SelectableText(errorMessage),
                      actions: [
                        ReaderDialogAction(
                          primary: true,
                          onPressed: () => Navigator.pop(context),
                          label: L10n.of(context).commonOk,
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
        if (isDuplicate && duplicateTitle != null)
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 2),
            child: Text(
              L10n.of(context).duplicateOf(duplicateTitle),
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
        if (errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 2),
            child: Text(
              'Error: ${errorMessage.length > 50 ? "${errorMessage.substring(0, 50)}..." : errorMessage}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.red,
              ),
            ),
          ),
      ],
    );
  }

  final supportedFiles = [...uniqueFiles, ...duplicateFiles];
  bool skipDuplicates = true;

  showReaderDialog(
      context: context,
      builder: (BuildContext context) {
        String currentHandlingFile = '';
        List<String> errorFiles = [];
        bool finished = false;
        Map<String, String> errorMessages = {};

        return StatefulBuilder(builder: (context, setState) {
          return ReaderDialog(
            title: Text(L10n.of(context).importNBooksSelected(fileList.length)),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(L10n.of(context)
                      .importSupportTypes(allowBookExtensions.join(' / '))),

                  const SizedBox(height: 10),

                  // show unique files
                  for (var file in uniqueFiles)
                    file.path == currentHandlingFile
                        ? bookItem(
                            file.path,
                            Container(
                              padding: const EdgeInsets.all(3),
                              width: 20,
                              height: 20,
                              child: const CircularProgressIndicator(),
                            ))
                        : bookItem(
                            file.path,
                            errorFiles.contains(file.path)
                                ? const Icon(Icons.error)
                                : const Icon(Icons.done),
                            errorMessage: errorFiles.contains(file.path)
                                ? errorMessages[file.path]
                                : null,
                          ),

                  // show unsupported files
                  if (unsupportedFiles.isNotEmpty) ...[
                    Divider(),
                    SizedBox(height: 10),
                    Text(L10n.of(context)
                        .importNBooksNotSupport(unsupportedFiles.length))
                  ],
                  for (var file in unsupportedFiles)
                    bookItem(file.path, const Icon(Icons.error)),

                  // show duplicate files
                  if (duplicateFiles.isNotEmpty) ...[
                    Divider(),
                    const SizedBox(height: 10),
                    Text(L10n.of(context).duplicateFile),
                  ],
                  for (var file in duplicateFiles)
                    if (skipDuplicates)
                      bookItem(
                        file.path,
                        const Icon(Icons.double_arrow_rounded),
                        isDuplicate: true,
                        duplicateTitle: duplicateInfo[file.path]?.title,
                      )
                    else
                      file.path == currentHandlingFile
                          ? bookItem(
                              file.path,
                              Container(
                                padding: const EdgeInsets.all(3),
                                width: 20,
                                height: 20,
                                child: const CircularProgressIndicator(),
                              ),
                              isDuplicate: true,
                              duplicateTitle: duplicateInfo[file.path]?.title,
                            )
                          : bookItem(
                              file.path,
                              errorFiles.contains(file.path)
                                  ? const Icon(Icons.error)
                                  : const Icon(Icons.done),
                              isDuplicate: true,
                              duplicateTitle: duplicateInfo[file.path]?.title,
                              errorMessage: errorFiles.contains(file.path)
                                  ? errorMessages[file.path]
                                  : null,
                            ),

                  // select skip duplicates
                  if (duplicateFiles.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Checkbox(
                          value: skipDuplicates,
                          onChanged: (value) {
                            setState(() {
                              skipDuplicates = value ?? true;
                            });
                          },
                        ),
                        Expanded(
                          child: Text(L10n.of(context).skipDuplicateFiles),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              ReaderDialogAction(
                onPressed: () {
                  Navigator.pop(context);
                  for (var file in supportedFiles) {
                    file.deleteSync();
                  }
                },
                label: L10n.of(context).commonCancel,
              ),
              if (uniqueFiles.isNotEmpty ||
                  (duplicateFiles.isNotEmpty && !skipDuplicates))
                TextButton(
                    onPressed: () async {
                      if (finished) {
                        Navigator.of(context).pop('dialog');
                        return;
                      }

                      List<File> filesToImport = [...uniqueFiles];
                      if (!skipDuplicates) {
                        filesToImport.addAll(duplicateFiles);
                      }

                      for (var file in filesToImport) {
                        AnxToast.show(path.basename(file.path));
                        setState(() {
                          currentHandlingFile = file.path;
                        });
                        try {
                          await importBook(file, ref);
                          setState(() {
                            currentHandlingFile = '';
                          });
                        } catch (e, stackTrace) {
                          AnxLog.severe('Failed to import ${file.path}: $e');
                          AnxLog.severe('Stack trace: $stackTrace');
                          setState(() {
                            errorFiles.add(file.path);
                            errorMessages[file.path] = e.toString();
                          });
                        }
                      }

                      // dumplicateFiles will be deleted if skipDuplicates is true
                      // if skipDuplicates is false, they will be imported
                      // and then deleted in the importBook function
                      if (skipDuplicates) {
                        for (var file in duplicateFiles) {
                          file.deleteSync();
                        }
                      }

                      setState(() {
                        finished = true;
                      });
                      ref.read(syncProvider.notifier).syncData(
                          SyncDirection.upload, ref,
                          trigger: SyncTrigger.auto);
                    },
                    child: Text(finished
                        ? L10n.of(context).commonOk
                        : L10n.of(context).importImportNBooks(
                            uniqueFiles.length +
                                (skipDuplicates ? 0 : duplicateFiles.length) -
                                errorFiles.length))),
            ],
          );
        });
      });
}

Future<void> importBook(File file, WidgetRef ref) async {
  String? md5 = await MD5Service.calculateFileMd5(file.path);

  if (file.path.split('.').last.toLowerCase() == 'txt') {
    final tempFile = await convertFromTxt(file);
    file.deleteSync();
    file = tempFile;
  }

  await getBookMetadata(file, md5: md5, ref: ref);
  ref.read(bookListProvider.notifier).refresh();
}

Future<void> pushToReadingPage(
  WidgetRef ref,
  BuildContext context,
  Book book, {
  String? cfi,
  String? heroTag,
}) async {
  if (book.isDeleted) {
    AnxToast.show(L10n.of(context).bookDeleted);
    return;
  }

  if (!File(book.fileFullPath).existsSync()) {
    ref.read(syncProvider.notifier).downloadBook(book);
    return;
  }

  if (EnvVar.enableInAppPurchase) {
    final iapAsync = ref.read(iapProvider);
    final isFeatureAvailable = iapAsync.maybeWhen(
      data: (state) => state.isFeatureAvailable,
      orElse: () => ref.read(iapProvider.notifier).cachedFeatureAvailable(),
    );

    if (!isFeatureAvailable) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (context) => const IAPPage(),
        ),
      );
      return;
    }
  }
  ref.read(aiChatProvider.notifier).clear();
  final initialThemes = await themeDao.selectThemes();
  ref.read(currentReadingProvider.notifier).start(
        CurrentReadingState(
          book: book,
          cfi: cfi,
        ),
      );

  final currentReading = ref.read(currentReadingProvider.notifier);
  final chapterContentBridge = ref.read(chapterContentBridgeProvider.notifier);
  final tocSearch = ref.read(tocSearchProvider.notifier);

  await Navigator.push(
    navigatorKey.currentContext!,
    CupertinoPageRoute(
      builder: (c) => ui.AnxBackdropScope(
        canSample: false,
        child: ReadingPage(
          key: readingPageKey,
          book: book,
          cfi: cfi,
          initialThemes: initialThemes,
          heroTag: heroTag,
        ),
      ),
    ),
  ).then((_) {
    AnxLog.info('ReadingPage: poped: ${book.title}');
    currentReading.finish();
    chapterContentBridge.state = null;
    tocSearch.clear();
    AnxLog.info('Pop successfully ReadingPage: ${book.title}');
  });
}

void updateBookRating(Book book, double rating) {
  book.rating = rating;
  bookDao.updateBook(book);
}

Future<void> resetBookCover(Book book) async {
  File file = File(book.fileFullPath);
  await getBookMetadata(file);
}

Future<void> saveBook(
  File file,
  String title,
  String author,
  String description,
  String? md5,
  String cover, {
  Book? provideBook,
}) async {
  // Extract original filename (without extension)
  final fileNameWithoutExt = path.basenameWithoutExtension(file.path);

  // Use original filename if title is invalid
  final effectiveTitle =
      (title == 'Unknown' || title.trim().isEmpty) ? fileNameWithoutExt : title;

  final newBookName =
      '${effectiveTitle.length > 20 ? effectiveTitle.substring(0, 20) : effectiveTitle}-${DateTime.now().millisecondsSinceEpoch}'
          // Strip characters that some WebDAV servers (e.g. Jianguoyun) reject (#989)
          .replaceAll(RegExp(r'[<>:"/\\|?*#%&@$^+=\[\]{}`~;!]'), '_')
          .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
          .trim();

  final extension = file.path.split('.').last;

  final dbFilePath = 'file/$newBookName.$extension';
  final filePath = getBasePath(dbFilePath);
  String? dbCoverPath = 'cover/$newBookName';
  // final coverPath = getBasePath(dbCoverPath);

  await file.copy(filePath);
  // remove cached file
  await file.delete();

  dbCoverPath = await saveImageToLocal(
    cover.isEmpty ? null : cover,
    dbCoverPath,
  );
  if (md5 != null) {
    provideBook ??= await bookDao.getBookByMd5(md5);
  }

  Book book = Book(
      id: provideBook != null ? provideBook.id : -1,
      title: provideBook?.title ?? effectiveTitle,
      coverPath: dbCoverPath,
      filePath: dbFilePath,
      lastReadPosition: provideBook?.lastReadPosition ?? '',
      readingPercentage: provideBook?.readingPercentage ?? 0,
      author: provideBook?.author ?? author,
      isDeleted: false,
      rating: provideBook?.rating ?? 0.0,
      md5: md5,
      createTime: provideBook?.createTime ?? DateTime.now(),
      updateTime: DateTime.now());

  book.id = await bookDao.insertBook(book);
  final context = navigatorKey.currentContext;
  if (context != null && context.mounted) {
    AnxToast.show(L10n.of(context).serviceImportSuccess);
  }
  return;
}

ExtractedBookMetadata _metadataFromParsedBook(ParsedBookMetadata metadata) {
  final title =
      metadata.title.trim().isEmpty ? 'Unknown' : metadata.title.trim();
  final author =
      metadata.author.trim().isEmpty ? 'Unknown' : metadata.author.trim();
  return ExtractedBookMetadata(
    title: title,
    author: author,
    description: metadata.description ?? '',
    cover: metadata.coverBase64DataUri ?? '',
  );
}

ExtractedBookMetadata _parseWebViewMetadata(Map<String, dynamic> metadata) {
  final rawTitle = metadata['title'];
  final title = (rawTitle is String && rawTitle.trim().isNotEmpty)
      ? rawTitle
      : 'Unknown';

  final authorData = metadata['author'];
  final String author;
  if (authorData is String && authorData.trim().isNotEmpty) {
    author = authorData;
  } else if (authorData is List) {
    final names = authorData
        .map((item) => item is String
            ? item
            : (item is Map ? item['name']?.toString() : null))
        .whereType<String>()
        .where((name) => name.trim().isNotEmpty)
        .toList();
    author = names.isEmpty ? 'Unknown' : names.join(', ');
  } else {
    author = 'Unknown';
  }

  final cover = metadata['cover'] is String ? metadata['cover'] as String : '';
  final description = metadata['description'] is String
      ? metadata['description'] as String
      : '';
  return ExtractedBookMetadata(
    title: title,
    author: author,
    description: description,
    cover: cover,
  );
}

Future<ExtractedBookMetadata> _extractMetadataWithHeadlessWebView(
  File file, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final serverFileName = Server().setTempFile(file);
  final bookUrl = 'http://127.0.0.1:${Server().port}/$serverFileName';
  AnxLog.info('import start: book url: $bookUrl');

  final importUrl = generateUrl(
    bookUrl,
    '',
    importing: true,
  );

  final completer = Completer<ExtractedBookMetadata>();
  final webview = AnxHeadlessWebView(
    webViewEnvironment: webViewEnvironment,
    initialUrl: importUrl,
    onWebViewCreated: (controller) {
      controller.addJavaScriptHandler(
        handlerName: 'onMetadata',
        callback: (args) {
          if (completer.isCompleted || args.isEmpty) {
            return null;
          }
          try {
            final raw = args.first;
            final metadata = raw is Map<String, dynamic>
                ? raw
                : Map<String, dynamic>.from(raw as Map);
            completer.complete(_parseWebViewMetadata(metadata));
          } catch (error, stackTrace) {
            if (!completer.isCompleted) {
              completer.completeError(error, stackTrace);
            }
          }
          return null;
        },
      );
    },
    onConsoleMessage: (controller, message, {required isError}) {
      if (isError) {
        if (!completer.isCompleted) {
          completer.completeError(Exception('Webview: $message'));
        }
        return;
      }
      AnxLog.info('Webview: $message');
    },
    onLoadError: (controller, url, code, message) {
      if (!completer.isCompleted) {
        completer.completeError(
          Exception('Failed to load import reader: [$code] $message'),
        );
      }
    },
    onLoadHttpError: (controller, url, statusCode, description) {
      if (!completer.isCompleted) {
        completer.completeError(
          Exception(
            'HTTP error while loading import reader: [$statusCode] $description',
          ),
        );
      }
    },
  );

  try {
    await webview.run();
    return await completer.future.timeout(
      timeout,
      onTimeout: () => throw TimeoutException(
        'Import: Get book metadata timeout',
        timeout,
      ),
    );
  } finally {
    try {
      await webview.dispose();
    } catch (error, stackTrace) {
      AnxLog.warning(
        'Import: failed to dispose isolated headless webview: $error\n$stackTrace',
      );
    }
  }
}

Future<void> getBookMetadata(
  File file, {
  Book? book,
  String? md5,
  WidgetRef? ref,
  @visibleForTesting BookContentEngine? contentEngine,
  @visibleForTesting bool? useNativeEngine,
  @visibleForTesting WebViewMetadataExtractor? webViewExtractor,
  @visibleForTesting BookMetadataSaver? bookSaver,
}) async {
  final enableNative = useNativeEngine ?? true;
  final nativeFormat =
      enableNative ? detectSupportedNativeBookFormat(file.path) : null;

  ExtractedBookMetadata? extracted;
  if (nativeFormat != null) {
    final engine = contentEngine ?? sharedBookContentEngine;
    try {
      final parsed = await engine.readMetadata(
        BookRef(path: file.path, format: nativeFormat),
      );
      extracted = _metadataFromParsedBook(parsed);
      AnxLog.info(
        'Import: extracted metadata via pure-Dart engine '
        '(format=$nativeFormat, file=${path.basename(file.path)})',
      );
    } catch (error, stackTrace) {
      AnxLog.warning(
        'Import: pure-Dart metadata parsing failed for ${file.path} '
        '(format=$nativeFormat), falling back to isolated WebView channel: '
        '$error\n$stackTrace',
      );
    }
  } else if (isPdfFilePath(file.path)) {
    AnxLog.info(
      'Import: routing PDF to isolated headless WebView channel '
      '(${path.basename(file.path)})',
    );
  } else if (!enableNative) {
    AnxLog.info(
      'Import: native book engine disabled; using isolated headless WebView '
      'channel (${path.basename(file.path)})',
    );
  }

  final ExtractedBookMetadata resolvedMetadata = extracted ??
      await _webViewMetadataLock.synchronized<ExtractedBookMetadata>(
        () => (webViewExtractor ?? _extractMetadataWithHeadlessWebView)(file),
      );

  await (bookSaver ?? saveBook)(
    file,
    resolvedMetadata.title,
    resolvedMetadata.author,
    resolvedMetadata.description,
    md5,
    resolvedMetadata.cover,
    provideBook: book,
  );
  ref?.read(bookListProvider.notifier).refresh();
}
