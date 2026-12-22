import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';

class ReadingNoteCaptureChoice {
  const ReadingNoteCaptureChoice(this.kind, {this.body = ''});
  final ReadingNoteCaptureKind kind;
  final String body;
}

Future<ReadingNoteCaptureChoice?> showReadingNoteQuickCaptureSheet(
  BuildContext context,
) async {
  final isEInk = isSettingsEInkMode(context);
  return showModalBottomSheet<ReadingNoteCaptureChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor:
        isEInk ? Colors.white : appleGroupedBackgroundColor(context),
    shape: isEInk
        ? const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: BorderSide(color: Colors.black, width: 1.5),
          )
        : const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
    builder: (sheetContext) => const _QuickCaptureSheet(),
  );
}

class _QuickCaptureSheet extends StatefulWidget {
  const _QuickCaptureSheet();

  @override
  State<_QuickCaptureSheet> createState() => _QuickCaptureSheetState();
}

class _QuickCaptureSheetState extends State<_QuickCaptureSheet> {
  bool _showInput = false;
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEInk = isSettingsEInkMode(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final secondary = appleSecondaryLabelColor(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isEInk)
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: appleGroupedDividerColor(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Text(
              L10n.of(context).notesCapture,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isEInk
                    ? Colors.black
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              L10n.of(context).notesCaptureHint,
              style: TextStyle(fontSize: 13, color: secondary),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _choice(
                    Icons.format_quote_rounded,
                    L10n.of(context).notesSaveHighlightOnly,
                    ReadingNoteCaptureKind.highlight),
                _choice(Icons.bolt_rounded, L10n.of(context).notesMarkKeyPoint,
                    ReadingNoteCaptureKind.keyPoint),
                _choice(
                    Icons.help_outline_rounded,
                    L10n.of(context).notesAskQuestion,
                    ReadingNoteCaptureKind.question),
                _choice(
                    Icons.balance_outlined,
                    L10n.of(context).notesMarkDisagree,
                    ReadingNoteCaptureKind.disagree),
                _choice(
                    Icons.task_alt_rounded,
                    L10n.of(context).notesMarkActionable,
                    ReadingNoteCaptureKind.actionable),
                _choice(Icons.inbox_outlined, L10n.of(context).notesLater,
                    ReadingNoteCaptureKind.later),
                AppleNotesFilterPill(
                  icon: Icons.edit_note_rounded,
                  label: L10n.of(context).notesAddText,
                  selected: _showInput,
                  onTap: () => setState(() => _showInput = true),
                ),
              ],
            ),
            if (_showInput) ...[
              const SizedBox(height: 14),
              AppleNoteSurfaceCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    hintText: L10n.of(context).notesThoughtHint,
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: isEInk ? 50 : 46,
                child: FilledButton(
                  style: isEInk
                      ? FilledButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          shape: const RoundedRectangleBorder(),
                        )
                      : null,
                  onPressed: () => Navigator.pop(
                    context,
                    ReadingNoteCaptureChoice(
                      ReadingNoteCaptureKind.manual,
                      body: _controller.text.trim(),
                    ),
                  ),
                  child: Text(L10n.of(context).notesSave),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _choice(IconData icon, String label, ReadingNoteCaptureKind kind) =>
      AppleNotesFilterPill(
        icon: icon,
        label: label,
        selected: false,
        onTap: () => Navigator.pop(
          context,
          ReadingNoteCaptureChoice(kind),
        ),
      );
}
