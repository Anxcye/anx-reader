import 'package:anx_reader/utils/localization/current_l10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/dao/reading_note.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/utils/convert_string_to_uint8list.dart';
import 'package:anx_reader/utils/save_file_to_download.dart';
import 'package:csv/csv.dart';
import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter/services.dart';
import 'package:anx_reader/utils/toast/common.dart';

enum ExportType { copy, md, txt, csv }

/// Shared by legacy and workspace exports so book titles cannot become paths.
String notesExportBaseName(String title) {
  final sanitized = title
      .replaceAll(RegExp(r'[\x00-\x1f/\\:*?"<>|]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  return sanitized.isEmpty ? 'notes' : sanitized;
}

Future<void> exportNotes(
  Book book,
  List<BookNote> notesList,
  ExportType exportType, {
  bool mergeChapterHeadings = false,
}) async {
  final exportItems = await _withFormalReadingNotes(book, notesList);
  if (exportItems.isEmpty) {
    return;
  }

  final groups = _groupNotesByChapter(exportItems, mergeChapterHeadings);
  final baseName = notesExportBaseName(book.title);

  switch (exportType) {
    case ExportType.copy:
      var notes = '${book.title}\n\t${book.author}\n\n';
      notes += groups.map(_formatPlainGroup).join('\n\n');

      await Clipboard.setData(ClipboardData(text: notes));
      AnxToast.show(currentL10n.notesPageCopied);
      break;

    case ExportType.md:
      var notes = '# ${book.title}\n\n *${book.author}*\n\n';
      notes += groups.map(_formatMarkdownGroup).join('');

      String? filePath = await saveFileToDownload(
          bytes: convertStringToUint8List(notes),
          fileName: '$baseName.md',
          mimeType: 'text/markdown');

      if (filePath != null) {
        AnxToast.show('${currentL10n.notesPageExportedTo} $filePath');
      }
      break;

    case ExportType.txt:
      var notes = groups.map(_formatPlainGroup).join('\n\n');
      String? filePath = await saveFileToDownload(
          bytes: convertStringToUint8List(notes),
          fileName: '$baseName.txt',
          mimeType: 'text/plain');
      if (filePath != null) {
        AnxToast.show('${currentL10n.notesPageExportedTo} $filePath');
      }
      break;

    case ExportType.csv:
      final string = formatBookNotesCsv(book, exportItems);

      String? filePath = await saveFileToDownload(
          bytes: Uint8List.fromList(gbk.encode(string)),
          fileName: '$baseName.csv',
          mimeType: 'text/csv');
      if (filePath != null) {
        AnxToast.show('${currentL10n.notesPageExportedTo} $filePath');
      }
      break;
  }
}

Future<List<BookNote>> _withFormalReadingNotes(
    Book book, List<BookNote> legacyNotes) async {
  final result =
      legacyNotes.map((note) => BookNote.fromDb(note.toMap())).toList();
  final legacyById = {
    for (final note in result)
      if (note.id != null) note.id!.toString(): note
  };
  for (final note in await readingNoteDaoInstance.notes(bookId: book.id)) {
    if (note.status == ReadingNoteStatus.trashed) continue;
    final blocks = await readingNoteDaoInstance.blocks(note.id);
    final sources = await readingNoteDaoInstance.sources(note.id);
    final annotationId = sources
        .where((source) => source.type == ReadingNoteSourceType.annotation)
        .map((source) => source.sourceRef)
        .firstOrNull;
    final aiText = blocks
        .where((block) => block.type == ReadingNoteBlockType.ai)
        .map((block) {
      final provenance = [
        block.metadata['providerId']?.toString() ?? '',
        block.metadata['model']?.toString() ?? '',
      ].where((value) => value.isNotEmpty).join(' · ');
      return '[AI organized${provenance.isEmpty ? '' : ' · $provenance'}]\n${block.content}';
    }).join('\n\n');
    final userText = blocks
        .where((block) => block.type == ReadingNoteBlockType.text)
        .map((block) => block.content)
        .where((value) => value.trim().isNotEmpty)
        .join('\n');
    final exportedText = [userText, aiText]
        .where((value) => value.trim().isNotEmpty)
        .join('\n\n');
    final existing = annotationId == null ? null : legacyById[annotationId];
    if (existing != null) {
      existing.readerNote = exportedText;
      continue;
    }
    final quote = blocks
        .where((block) => block.type == ReadingNoteBlockType.quote)
        .map((block) => block.content)
        .join('\n');
    final source = sources.firstOrNull;
    result.add(BookNote(
      bookId: book.id,
      content: quote,
      cfi: source?.cfi ?? '',
      chapter: source?.chapterTitle ?? '',
      type: 'readingNote',
      color: '',
      readerNote: exportedText,
      createTime: DateTime.fromMillisecondsSinceEpoch(note.createdAt),
      updateTime: DateTime.fromMillisecondsSinceEpoch(note.updatedAt),
    ));
  }
  return result;
}

class _ChapterGroup {
  final String chapter;
  final List<BookNote> notes;

  _ChapterGroup(this.chapter, this.notes);
}

List<_ChapterGroup> _groupNotesByChapter(
    List<BookNote> notes, bool mergeChapters) {
  if (!mergeChapters) {
    return notes.map((note) => _ChapterGroup(note.chapter, [note])).toList();
  }

  final groups = <String, List<BookNote>>{};
  for (final note in notes) {
    groups.putIfAbsent(note.chapter, () => []).add(note);
  }
  return groups.entries
      .map((entry) => _ChapterGroup(entry.key, entry.value))
      .toList();
}

String _formatPlainGroup(_ChapterGroup group) {
  final buffer = StringBuffer();
  if (group.chapter.isNotEmpty) {
    buffer.writeln(group.chapter);
  }
  for (final note in group.notes) {
    if (note.content.isNotEmpty) {
      buffer.writeln('\t${note.content}');
    }
    if (note.readerNote != null && note.readerNote!.isNotEmpty) {
      buffer.writeln('\t\t${note.readerNote}');
    }
    buffer.writeln();
  }
  return buffer.toString().trim();
}

String _formatMarkdownGroup(_ChapterGroup group) {
  final buffer = StringBuffer();
  buffer.writeln('## ${group.chapter}\n');
  for (final note in group.notes) {
    if (note.content.isNotEmpty) {
      buffer.writeln('> ${note.content}\n');
    }
    if (note.readerNote != null && note.readerNote!.isNotEmpty) {
      buffer.writeln('${note.readerNote}\n');
    }
    buffer.writeln();
  }
  return buffer.toString();
}

String formatReadingNotesMarkdown(
  Book book,
  List<ReadingNoteListItem> items, {
  bool mergeChapterHeadings = true,
}) {
  if (items.isEmpty) return '';
  final notes = items.map(_itemToExportBookNote).toList();
  final groups = _groupNotesByChapter(notes, mergeChapterHeadings);
  final buffer = StringBuffer('# ${book.title}\n\n');
  if (book.author.trim().isNotEmpty) {
    buffer.writeln('*${book.author.trim()}*\n');
  }
  for (final group in groups) {
    buffer.write(_formatMarkdownGroup(group));
  }
  return buffer.toString().trimRight();
}

String formatReadingNotesPlain(
  Book book,
  List<ReadingNoteListItem> items, {
  bool mergeChapterHeadings = true,
}) {
  if (items.isEmpty) return '';
  final notes = items.map(_itemToExportBookNote).toList();
  final groups = _groupNotesByChapter(notes, mergeChapterHeadings);
  final header = book.author.trim().isNotEmpty
      ? '${book.title}\n\t${book.author.trim()}\n\n'
      : '${book.title}\n\n';
  return '$header${groups.map(_formatPlainGroup).join('\n\n')}'.trimRight();
}

String formatReadingNotesCsv(Book book, List<ReadingNoteListItem> items) =>
    formatBookNotesCsv(book, items.map(_itemToExportBookNote));

String formatBookNotesCsv(Book book, Iterable<BookNote> notes) {
  final rows = <List<dynamic>>[
    [
      'Book',
      'Author',
      'Chapter',
      'Content',
      'Reader Note',
      'Type',
      'Color',
      'Create Time',
      'Update Time',
    ],
    ...notes.map(
      (note) => [
        book.title,
        book.author,
        note.chapter,
        note.content,
        note.readerNote ?? '',
        note.type,
        note.color.isEmpty ? '' : '#${note.color}',
        (note.createTime ?? note.updateTime).toIso8601String(),
        note.updateTime.toIso8601String(),
      ],
    ),
  ];
  return const ListToCsvConverter().convert(rows);
}

Future<void> exportReadingNoteItems(
  Book book,
  List<ReadingNoteListItem> items,
  ExportType exportType, {
  bool mergeChapterHeadings = true,
}) async {
  if (items.isEmpty) return;
  final baseName = notesExportBaseName(book.title);
  switch (exportType) {
    case ExportType.copy:
      final text = formatReadingNotesPlain(
        book,
        items,
        mergeChapterHeadings: mergeChapterHeadings,
      );
      await Clipboard.setData(ClipboardData(text: text));
      AnxToast.show(currentL10n.notesPageCopied);
      break;
    case ExportType.md:
      final markdown = formatReadingNotesMarkdown(
        book,
        items,
        mergeChapterHeadings: mergeChapterHeadings,
      );
      final filePath = await saveFileToDownload(
        bytes: convertStringToUint8List(markdown),
        fileName: '$baseName.md',
        mimeType: 'text/markdown',
      );
      if (filePath != null) {
        AnxToast.show(
          '${currentL10n.notesPageExportedTo} $filePath',
        );
      }
      break;
    case ExportType.txt:
      final plain = formatReadingNotesPlain(
        book,
        items,
        mergeChapterHeadings: mergeChapterHeadings,
      );
      final filePath = await saveFileToDownload(
        bytes: convertStringToUint8List(plain),
        fileName: '$baseName.txt',
        mimeType: 'text/plain',
      );
      if (filePath != null) {
        AnxToast.show(
          '${currentL10n.notesPageExportedTo} $filePath',
        );
      }
      break;
    case ExportType.csv:
      final csv = formatReadingNotesCsv(book, items);
      final filePath = await saveFileToDownload(
        bytes: Uint8List.fromList(gbk.encode(csv)),
        fileName: '$baseName.csv',
        mimeType: 'text/csv',
      );
      if (filePath != null) {
        AnxToast.show(
          '${currentL10n.notesPageExportedTo} $filePath',
        );
      }
      break;
  }
}

Future<void> exportSingleReadingNote(
  ReadingNoteListItem item,
  ExportType exportType,
) =>
    exportReadingNoteItems(
      item.book,
      [item],
      exportType,
      mergeChapterHeadings: false,
    );

BookNote _itemToExportBookNote(ReadingNoteListItem item) {
  final doc = item.document;
  final aiText = doc == null
      ? ''
      : doc.blocks
          .where((block) => block.type == ReadingNoteBlockType.ai)
          .map((block) {
          final provenance = [
            block.metadata['providerId']?.toString() ?? '',
            block.metadata['model']?.toString() ?? '',
          ].where((value) => value.isNotEmpty).join(' · ');
          return '[AI organized${provenance.isEmpty ? '' : ' · $provenance'}]\n${block.content}';
        }).join('\n\n');
  final tagsLine = doc == null || doc.tags.isEmpty
      ? ''
      : doc.tags.map((tag) => '#${tag.name}').join(' ');
  final titleLine = item.title.trim();
  final bodyLine = item.body.trim();
  final mergedNote = [
    if (titleLine.isNotEmpty) titleLine,
    if (bodyLine.isNotEmpty) bodyLine,
    if (aiText.isNotEmpty) aiText,
    if (tagsLine.isNotEmpty) tagsLine,
  ].join('\n\n');
  final createdAt = doc != null
      ? DateTime.fromMillisecondsSinceEpoch(doc.note.createdAt)
      : (item.legacyAnnotation?.createTime ?? DateTime.now());
  final updatedAt = item.updatedAt > 0
      ? DateTime.fromMillisecondsSinceEpoch(item.updatedAt)
      : (item.legacyAnnotation?.updateTime ?? createdAt);
  return BookNote(
    id: item.legacyAnnotation?.id,
    bookId: item.book.id,
    content: item.quote,
    cfi: item.cfi ?? '',
    chapter: item.chapter,
    type: item.legacyAnnotation?.type ??
        (doc?.note.captureKind.name ?? 'readingNote'),
    color: item.legacyAnnotation?.color ?? '',
    readerNote: mergedNote,
    createTime: createdAt,
    updateTime: updatedAt,
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
