import 'dart:io';
import 'dart:math';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:anx_reader/service/convert_to_epub/markdown/convert_from_markdown.dart';
import 'package:anx_reader/service/md5_service.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/delete_confirm.dart';
import 'package:anx_reader/widgets/icon_and_text.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:iconsx_plus/iconsx_plus.dart';
import 'package:path/path.dart' as p;

enum _BookSheetOutcome { resume, detail }

Future<void> showBookActionSheet(
  BuildContext context,
  Book book, {
  WidgetRef? ref,
}) async {
  final outcome = await showProgressiveSheet<_BookSheetOutcome>(
    context: context,
    title: book.title,
    initialDetent: SheetDetent.half,
    halfFraction: 0.48,
    fullFraction: 0.72,
    showBuiltInChrome: true,
    builder: (_) => BookBottomSheet(book: book),
  );
  if (!context.mounted || outcome == null) return;
  switch (outcome) {
    case _BookSheetOutcome.detail:
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => BookDetail(book: book),
        ),
      );
    case _BookSheetOutcome.resume:
      final WidgetRef? effectiveRef =
          ref ?? (context is WidgetRef ? context as WidgetRef : null);
      if (effectiveRef != null) {
        await pushToReadingPage(effectiveRef, context, book);
      }
  }
}

class BookBottomSheet extends ConsumerWidget {
  const BookBottomSheet({
    super.key,
    required this.book,
  });

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> handleDelete(BuildContext context) async {
      final bookListNotifier = ref.read(bookListProvider.notifier);
      await bookDao.updateBook(Book(
        id: book.id,
        title: book.title,
        coverPath: book.coverPath,
        filePath: book.filePath,
        lastReadPosition: book.lastReadPosition,
        readingPercentage: book.readingPercentage,
        author: book.author,
        isDeleted: true,
        description: book.description,
        rating: book.rating,
        md5: book.md5,
        createTime: book.createTime,
        updateTime: DateTime.now(),
      ));
      await bookListNotifier.refresh();
      final bookFile = File(book.fileFullPath);
      if (await bookFile.exists()) {
        await bookFile.delete();
      }
      final coverFile = File(book.coverFullPath);
      if (await coverFile.exists()) {
        await coverFile.delete();
      }
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }

    void handleDetail(BuildContext context) {
      Navigator.of(context).pop(_BookSheetOutcome.detail);
    }

    void handleUpload(BuildContext context) {
      final syncNotifier = ref.read(syncProvider.notifier);
      final syncStatusNotifier = ref.read(syncStatusProvider.notifier);
      Future<void> core() async {
        await syncNotifier.releaseBook(book);
        syncStatusNotifier.refresh();
      }

      if (Prefs().shouldShowHint(HintKey.releaseLocalSpace)) {
        SmartDialog.show(
          builder: (context) => AlertDialog(
            title: Text(L10n.of(context).bookSyncStatusReleaseSpaceDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(L10n.of(context).bookSyncStatusReleaseSpaceDialogContent),
                Row(
                  children: [
                    StatefulBuilder(builder: (context, setState) {
                      return Checkbox(
                          value: !Prefs()
                              .shouldShowHint(HintKey.releaseLocalSpace),
                          onChanged: (value) {
                            value = !(value ?? false);
                            Prefs()
                                .setShowHint(HintKey.releaseLocalSpace, value);
                            setState(() {});
                          });
                    }),
                    Text(L10n.of(context).bookSyncStatusDoNotShowAgain),
                  ],
                )
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  SmartDialog.dismiss();
                },
                child: Text(L10n.of(context).commonCancel),
              ),
              TextButton(
                onPressed: () {
                  SmartDialog.dismiss();
                  core();
                },
                child: Text(L10n.of(context).commonConfirm),
              ),
            ],
          ),
        );
      } else {
        syncNotifier.releaseBook(book);
      }
    }

    Future<void> handleShare() async {
      await shareFile(
        title: '${book.title}.${book.filePath.split('.').last}',
        filePath: book.fileFullPath,
      );
    }

    String formatSize(int bytes) {
      if (bytes <= 0) return '0 B';
      const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
      var i = (log(bytes) / log(1024)).floor();
      return '${(bytes / pow(1024, i)).toStringAsFixed(2)} ${suffixes[i]}';
    }

    Future<void> handleReplace(BuildContext context) async {
      final l10n = L10n.of(context);
      final bookListNotifier = ref.read(bookListProvider.notifier);
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result == null) return;
      PlatformFile newFile = result.files.first;
      String extension =
          p.extension(newFile.name).replaceAll('.', '').toLowerCase();
      if (!allowBookExtensions.contains(extension)) {
        AnxToast.show(l10n.bookBottomSheetUnsupportedFileFormat(extension));
        return;
      }

      File newFileObj = File(newFile.path!);

      if (!context.mounted) return;

      int newSize = await newFileObj.length();
      int oldSize = 0;
      if (await File(book.fileFullPath).exists()) {
        oldSize = await File(book.fileFullPath).length();
      }

      bool? confirm = await SmartDialog.show(
        builder: (context) => AlertDialog(
          title: Text(L10n.of(context).commonAttention),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(L10n.of(context)
                  .bookBottomSheetOriginalFileSize(formatSize(oldSize))),
              Text(L10n.of(context)
                  .bookBottomSheetNewFileSize(formatSize(newSize))),
              const SizedBox(height: 10),
              Text(
                L10n.of(context).bookBottomSheetReplaceWarning,
                style: const TextStyle(color: Colors.red),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                SmartDialog.dismiss(result: false);
              },
              child: Text(L10n.of(context).commonCancel),
            ),
            TextButton(
              onPressed: () {
                SmartDialog.dismiss(result: true);
              },
              child: Text(L10n.of(context).commonConfirm),
            ),
          ],
        ),
      );

      if (confirm != true) return;

      try {
        String extension = p.extension(newFile.name);
        File fileToProcess = newFileObj;

        // Text-based formats are normalized to EPUB for the reader pipeline.
        if (extension.toLowerCase() == '.txt') {
          fileToProcess = await convertFromTxt(newFileObj);
          extension = '.epub';
        } else if ({'.md', '.markdown'}.contains(extension.toLowerCase())) {
          fileToProcess = await convertFromMarkdown(newFileObj);
          extension = '.epub';
        }

        String title = book.title;
        String nameWithoutExtension =
            '${title.length > 20 ? title.substring(0, 20) : title}-${DateTime.now().millisecondsSinceEpoch}'
                .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
                .replaceAll('\n', '')
                .replaceAll('\r', '')
                .trim();
        String newFileName = '$nameWithoutExtension$extension';
        String newRelativePath = 'file/$newFileName';
        String newDestPath = getBasePath(newRelativePath);

        // Copy new file
        await fileToProcess.copy(newDestPath);

        // Calculate MD5
        String? newMd5 = await MD5Service.calculateFileMd5(newDestPath);

        // Update DB
        await bookDao.updateBook(book.copyWith(
          filePath: newRelativePath,
          md5: newMd5,
          updateTime: DateTime.now(),
        ));

        // Delete old file if path is different
        if (book.fileFullPath != newDestPath) {
          final oldFile = File(book.fileFullPath);
          if (await oldFile.exists()) {
            await oldFile.delete();
          }
        }

        // Clean up temporary file if TXT conversion happened
        if (fileToProcess != newFileObj) {
          if (await fileToProcess.exists()) {
            await fileToProcess.delete();
          }
        }

        await bookListNotifier.refresh();
        if (context.mounted && Prefs().webdavStatus) {
          ref.read(syncProvider.notifier).syncData(SyncDirection.upload, null);
        }
        if (context.mounted) Navigator.pop(context);
      } catch (e) {
        AnxToast.show(l10n.bookBottomSheetReplaceFailed(e.toString()));
      }
    }

    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final pct = (book.readingPercentage * 100).clamp(0.0, 100.0);

    final actions = [
      (
        key: const ValueKey('book-sheet-detail-btn'),
        icon: EvaIcons.info_outline,
        text: L10n.of(context).notesPageDetail,
        onTap: () => handleDetail(context),
      ),
      (
        key: const ValueKey('book-sheet-share-btn'),
        icon: EvaIcons.share,
        text: L10n.of(context).shareFile,
        onTap: () => handleShare(),
      ),
      (
        key: const ValueKey('book-sheet-replace-btn'),
        icon: EvaIcons.refresh,
        text: L10n.of(context).bookBottomSheetReplaceFile,
        onTap: () => handleReplace(context),
      ),
      (
        key: const ValueKey('book-sheet-release-btn'),
        icon: EvaIcons.cloud_upload,
        text: L10n.of(context).bookSyncStatusReleaseSpace,
        onTap: () => handleUpload(context),
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tokens.bgSubtle,
              borderRadius: BorderRadius.circular(tokens.innerCardRadius),
              border: Border.all(
                color: isEInk ? Colors.black : tokens.borderHairline,
                width: tokens.borderWidth,
              ),
            ),
            child: Row(
              children: [
                BookCover(
                  book: book,
                  width: 48,
                  height: 68,
                  radius: isEInk ? 0 : 6,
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
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      if (book.author.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          book.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        '${pct.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tokens.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        isEInk ? Colors.black : tokens.accentPrimary,
                    foregroundColor: isEInk
                        ? Colors.white
                        : Theme.of(context).colorScheme.onPrimary,
                    minimumSize: Size(
                      tokens.minTapTarget,
                      isEInk ? tokens.minTapTarget : 38,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(tokens.innerCardRadius),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop(_BookSheetOutcome.resume);
                  },
                  child: Text(isZh ? '续读' : 'Resume'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final action in actions)
            ListTile(
              key: action.key,
              minVerticalPadding: isEInk ? 12 : 6,
              leading: Icon(action.icon, color: tokens.textPrimary),
              title: Text(action.text),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: action.onTap,
            ),
          Divider(color: tokens.borderHairline, height: 20),
          Center(
            child: DeleteConfirm(
              delete: () {
                handleDelete(context);
              },
              deleteIcon: IconAndText(
                icon: Icon(
                  EvaIcons.trash,
                  color: isEInk ? Colors.black : Colors.redAccent,
                ),
                text: L10n.of(context).commonDelete,
              ),
              confirmIcon: IconAndText(
                icon: Icon(
                  EvaIcons.checkmark_circle_2,
                  color: isEInk ? Colors.black : Colors.red,
                ),
                text: L10n.of(context).commonConfirm,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
