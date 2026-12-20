import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'book_notes_state.freezed.dart';

enum NotesSortField { createdTime, cfi }

enum SortDirection { asc, desc }

@freezed
abstract class NotesSortMode with _$NotesSortMode {
  const factory NotesSortMode({
    required NotesSortField field,
    required SortDirection direction,
  }) = _NotesSortMode;

  const NotesSortMode._();

  NotesSortMode toggleDirection() {
    return copyWith(
      direction: direction == SortDirection.asc
          ? SortDirection.desc
          : SortDirection.asc,
    );
  }

  NotesSortMode changeField(NotesSortField newField) {
    if (field == newField) {
      return toggleDirection();
    }
    return copyWith(field: newField);
  }
}

@freezed
abstract class BookNotesState with _$BookNotesState {
  const BookNotesState._();

  const factory BookNotesState({
    required Book book,
    required List<BookNote> allNotes,
    required List<BookNote> visibleNotes,
    required NotesSortMode viewSortMode,
    required NotesSortMode exportSortMode,
    required bool showBookmarks,
    required Set<String> enabledTypeColors,
    @Default(<String>[]) List<String> availableColors,
    required Set<int> selectedNoteIds,
  }) = _BookNotesState;

  int get totalNotes => allNotes.length;

  bool get isSelecting => selectedNoteIds.isNotEmpty;

  List<BookNote> get selectedNotes => allNotes
      .where((note) => note.id != null && selectedNoteIds.contains(note.id))
      .toList();

  bool get showAllNotes => visibleNotes.length == allNotes.length;
}

extension NoteFilterDefaults on BookNotesState {
  static List<String> availableColors({
    Iterable<String> presetColors = notesColors,
    Iterable<BookNote> notes = const [],
  }) {
    final result = <String>[];
    final seen = <String>{};

    void addColor(String raw) {
      final normalized = normalizeAnnotationColor(raw);
      if (seen.add(normalized)) {
        result.add(normalized);
      }
    }

    for (final color in presetColors) {
      addColor(color);
    }
    for (final note in notes) {
      if (note.type == 'bookmark' || note.color.trim().isEmpty) {
        continue;
      }
      addColor(note.color);
    }

    if (result.isEmpty) {
      return List<String>.from(notesColors);
    }
    return result;
  }

  static Set<String> initialTypeColorSelection({
    Iterable<String> presetColors = notesColors,
    Iterable<BookNote> notes = const [],
  }) {
    final Set<String> values = {};
    final colors = availableColors(presetColors: presetColors, notes: notes);
    for (final type in notesType) {
      for (final color in colors) {
        values.add('${type.type}#$color');
      }
    }
    return values;
  }
}
