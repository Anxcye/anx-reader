import 'dart:io';
import 'dart:math';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:anx_reader/service/md5_service.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// Keep the shelf interactive: a dragged book must still reach another folder.
PersistentBottomSheetController showBookDragActions(
    BuildContext context, Book book) {
  final theme = ui.AnxTheme.of(context);
  // Scaffold strips bottom padding from persistent sheets. Read the inset
  // from its parent so actions clear the home indicator.
  final scaffold = Scaffold.of(context);
  return showBottomSheet(
    context: context,
    elevation: 0,
    backgroundColor: Colors.transparent,
    showDragHandle: false,
    shape: const RoundedRectangleBorder(),
    sheetAnimationStyle: theme.motion ? null : AnimationStyle.noAnimation,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => ui.AnxSheetSurface(
      minimumBottomInset: MediaQuery.paddingOf(scaffold.context).bottom,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
        child: BookBottomSheet(book: book),
      ),
    ),
  );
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
      final list = ref.read(bookListProvider.notifier);
      Navigator.pop(context);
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
      list.refresh();
      try {
        final bookFile = File(book.fileFullPath);
        if (await bookFile.exists()) await bookFile.delete();
        final coverFile = File(book.coverFullPath);
        if (await coverFile.exists()) await coverFile.delete();
      } catch (e) {
        AnxLog.warning('Could not remove deleted book files: $e');
      }
    }

    void handleDetail(BuildContext context) {
      Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => BookDetail(book: book),
        ),
      );
    }

    void handleUpload(BuildContext context) {
      Future<void> core() async {
        await ref.read(syncProvider.notifier).releaseBook(book);
        ref.read(syncStatusProvider.notifier).refresh();
      }

      if (Prefs().shouldShowHint(HintKey.releaseLocalSpace)) {
        showReaderDialog(
          context: context,
          builder: (context) => ReaderDialog(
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
                    Expanded(
                        child: Text(
                            L10n.of(context).bookSyncStatusDoNotShowAgain)),
                  ],
                )
              ],
            ),
            actions: [
              ReaderDialogAction(
                onPressed: () {
                  Navigator.pop(context);
                },
                label: L10n.of(context).commonCancel,
              ),
              ReaderDialogAction(
                primary: true,
                onPressed: () {
                  Navigator.pop(context);
                  core();
                },
                label: L10n.of(context).commonConfirm,
              ),
            ],
          ),
        );
      } else {
        ref.read(syncProvider.notifier).releaseBook(book);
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
      FilePickerResult? result;
      try {
        result = await FilePicker.platform.pickFiles(
          type: FileType.any,
          allowMultiple: false,
        );
      } catch (e) {
        if (!context.mounted) return;
        AnxToast.show(L10n.of(context).filePickerFailed(e.toString()));
        return;
      }

      if (result == null || !context.mounted) return;
      PlatformFile newFile = result.files.first;
      String extension =
          p.extension(newFile.name).replaceAll('.', '').toLowerCase();
      if (!allowBookExtensions.contains(extension)) {
        AnxToast.show(
            L10n.of(context).bookBottomSheetUnsupportedFileFormat(extension));
        return;
      }

      File newFileObj = File(newFile.path!);

      int newSize = await newFileObj.length();
      int oldSize = 0;
      if (await File(book.fileFullPath).exists()) {
        oldSize = await File(book.fileFullPath).length();
      }

      if (!context.mounted) return;
      final confirm = await showReaderDialog<bool>(
        context: context,
        builder: (context) => ReaderDialog(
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
            ReaderDialogAction(
              onPressed: () {
                Navigator.pop(context, false);
              },
              label: L10n.of(context).commonCancel,
            ),
            ReaderDialogAction(
              primary: true,
              onPressed: () {
                Navigator.pop(context, true);
              },
              label: L10n.of(context).commonConfirm,
            ),
          ],
        ),
      );

      if (confirm != true) return;

      try {
        String extension = p.extension(newFile.name);
        File fileToProcess = newFileObj;

        // Convert TXT to EPUB if needed
        if (extension.toLowerCase() == '.txt') {
          fileToProcess = await convertFromTxt(newFileObj);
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

        ref.read(bookListProvider.notifier).refresh();
        if (context.mounted) Navigator.pop(context);

        if (Prefs().webdavStatus) {
          ref.read(syncProvider.notifier).syncData(SyncDirection.upload, ref);
        }
      } catch (e) {
        if (!context.mounted) return;
        AnxToast.show(
            L10n.of(context).bookBottomSheetReplaceFailed(e.toString()));
      }
    }

    final l10n = L10n.of(context);
    final theme = ui.AnxTheme.of(context);
    return Row(
      children: [
        BookCover(
            book: book,
            width: 44,
            height: 64,
            radius: theme.corners(8).topLeft.x),
        const SizedBox(width: 12),
        Expanded(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: theme.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            if (book.author.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: theme.secondary, fontSize: 13)),
            ],
          ],
        )),
        const SizedBox(width: 6),
        _DeleteBookAction(onConfirm: () => handleDelete(context)),
        ui.AnxContextMenu(
          label: l10n.more,
          closeLabel: MaterialLocalizations.of(context).closeButtonTooltip,
          anchorBuilder: (context, open) => _BookAction(
              label: l10n.more, glyph: ui.AnxGlyph.more, onTap: open),
          items: [
            ui.AnxMenuItem(l10n.shareFile, ui.AnxGlyph.share, handleShare),
            ui.AnxMenuItem(l10n.bookBottomSheetReplaceFile, ui.AnxGlyph.refresh,
                () => handleReplace(context)),
            ui.AnxMenuItem(l10n.bookSyncStatusReleaseSpace, ui.AnxGlyph.cloudUp,
                () => handleUpload(context)),
            ui.AnxMenuItem(l10n.notesPageDetail, ui.AnxGlyph.info,
                () => handleDetail(context)),
          ],
        ),
      ],
    );
  }
}

class _DeleteBookAction extends StatefulWidget {
  const _DeleteBookAction({required this.onConfirm});
  final VoidCallback onConfirm;
  @override
  State<_DeleteBookAction> createState() => _DeleteBookActionState();
}

class _DeleteBookActionState extends State<_DeleteBookAction> {
  bool confirming = false;
  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return TapRegion(
      onTapOutside: (_) {
        if (confirming) setState(() => confirming = false);
      },
      child: _BookAction(
        label: confirming ? l10n.commonConfirm : l10n.commonDelete,
        glyph: confirming ? ui.AnxGlyph.check : ui.AnxGlyph.trash,
        destructive: confirming,
        onTap: () {
          if (confirming) {
            widget.onConfirm();
          } else {
            setState(() => confirming = true);
          }
        },
      ),
    );
  }
}

class _BookAction extends StatelessWidget {
  const _BookAction(
      {required this.label,
      required this.glyph,
      required this.onTap,
      this.destructive = false});
  final String label;
  final ui.AnxGlyph glyph;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = ui.AnxTheme.of(context);
    final color = destructive && !theme.ink
        ? Theme.of(context).colorScheme.error
        : theme.text;
    return ui.AnxPress(
        label: label,
        onTap: onTap,
        child: SizedBox(
            width: 60,
            height: 60,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ui.AnxLineIcon(glyph, size: 21, color: color),
                const SizedBox(height: 5),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        style: TextStyle(fontSize: 13, color: color))),
              ],
            )));
  }
}
