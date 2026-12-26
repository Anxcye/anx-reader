import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/tb_groups.dart';
import 'package:anx_reader/widgets/bookshelf/book_item.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BookOpenedFolder extends ConsumerStatefulWidget {
  const BookOpenedFolder({
    super.key,
    required this.books,
    required this.groupName,
  });

  final List<Book> books;
  final String groupName;

  @override
  ConsumerState<BookOpenedFolder> createState() => _BookOpenedFolderState();
}

class _BookOpenedFolderState extends ConsumerState<BookOpenedFolder> {
  bool isEditing = false;
  bool isEditingName = false;
  List<Book> books = [];
  late TextEditingController _nameController;
  String currentGroupName = "";

  @override
  void initState() {
    super.initState();
    books = List.of(widget.books);
    currentGroupName = widget.groupName;
    _nameController = TextEditingController(text: currentGroupName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _updateGroupName() async {
    if (books.isEmpty) return;

    final groupId = books.first.groupId;
    if (groupId <= 0) return;

    try {
      final group = await ref.read(groupDaoProvider.notifier).getGroup(groupId);
      if (group == null) return;
      final updatedGroup = group.copyWith(name: _nameController.text);
      await ref.read(groupDaoProvider.notifier).updateGroup(updatedGroup);

      setState(() {
        currentGroupName = _nameController.text;
        isEditingName = false;
      });
    } catch (e) {
      // Handle error
      setState(() {
        isEditingName = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ReaderDialog(
      maxWidth: 720,
      scrollableContent: true,
      title: isEditingName
          ? Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    autofocus: true,
                  ),
                ),
                IconButton(
                  icon: const ui.AnxLineIcon(ui.AnxGlyph.check),
                  onPressed: _updateGroupName,
                ),
                IconButton(
                  icon: const ui.AnxLineIcon(ui.AnxGlyph.close),
                  onPressed: () {
                    setState(() {
                      _nameController.text = currentGroupName;
                      isEditingName = false;
                    });
                  },
                ),
              ],
            )
          : InkWell(
              onTap: () {
                setState(() {
                  isEditingName = true;
                });
              },
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      currentGroupName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ui.AnxLineIcon(
                    ui.AnxGlyph.edit,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ),
      content: LayoutBuilder(builder: (context, box) {
        const spacing = 12.0;
        final columns = (box.maxWidth / (Prefs().bookCoverWidth + spacing))
            .ceil()
            .clamp(1, 12);
        final width = (box.maxWidth - spacing * (columns - 1)) / columns;
        final height =
            width * 1.48 + MediaQuery.textScalerOf(context).scale(58);
        final rows = (books.length / columns).ceil();
        final gridHeight = rows * (height + spacing);
        return SizedBox(
          height: gridHeight.clamp(0.0, box.maxHeight),
          child: GridView.builder(
              key: const ValueKey('folder-books'),
              primary: false,
              physics: box.hasBoundedHeight
                  ? null
                  : const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisExtent: height,
                crossAxisSpacing: spacing,
                mainAxisSpacing: spacing,
              ),
              itemCount: books.length,
              itemBuilder: (context, index) => Stack(
                    children: [
                      BookItem(
                          key: ValueKey(books[index].id), book: books[index]),
                      isEditing
                          ? Positioned(
                              right: 0,
                              top: 0,
                              child: IconButton(
                                onPressed: () {
                                  ref
                                      .read(bookListProvider.notifier)
                                      .removeFromGroup(books[index]);
                                  books.removeAt(index);
                                  if (books.isEmpty) {
                                    Navigator.pop(context);
                                  }
                                  setState(() {});
                                },
                                icon: const Icon(
                                  Icons.remove_circle,
                                  size: 30,
                                  color: Colors.red,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ],
                  )),
        );
      }),
      actions: [
        ReaderDialogAction(
            onPressed: () {
              ref.read(bookListProvider.notifier).dissolveGroup(books);
              Navigator.pop(context);
            },
            label: L10n.of(context).commonDissolve),
        ReaderDialogAction(
            onPressed: () {
              isEditing = !isEditing;
              setState(() {});
            },
            primary: true,
            label: isEditing
                ? L10n.of(context).commonCancel
                : L10n.of(context).commonEdit),
      ],
    );
  }
}
