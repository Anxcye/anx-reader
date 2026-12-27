import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/book_notes/book_notes_list.dart';
import 'package:anx_reader/widgets/reading_page/widget_title.dart';
import 'package:flutter/material.dart';

import 'package:anx_reader/models/book.dart';

class ReadingNotes extends StatelessWidget {
  const ReadingNotes({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // Keep the reading preview on taller screens; the enclosing viewport
      // may shrink this on landscape, small windows or with the keyboard.
      height: (MediaQuery.sizeOf(context).height - 300)
          .clamp(220.0, double.infinity),
      child: ListView(
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        children: [
          widgetTitle(L10n.of(context).navBarNotes, null),
          BookNotesList(book: book, reading: true),
        ],
      ),
    );
  }
}
