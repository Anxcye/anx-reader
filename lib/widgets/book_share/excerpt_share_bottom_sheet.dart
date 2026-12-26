import 'dart:io';
import 'dart:ui' as ui;

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/excerpt_share_template.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/font_model.dart';
import 'package:anx_reader/providers/font_list.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/save_img.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/book_share/excerpt_share_card.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader_ui/anx_ui.dart' as anx;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

class ExcerptShareBottomSheet extends ConsumerStatefulWidget {
  final String bookTitle;
  final String author;
  final String excerpt;
  final String? chapter;

  const ExcerptShareBottomSheet({
    super.key,
    required this.bookTitle,
    required this.author,
    required this.excerpt,
    this.chapter,
  });

  @override
  ConsumerState<ExcerptShareBottomSheet> createState() =>
      _ExcerptShareBottomSheetState();
}

class _ExcerptShareBottomSheetState
    extends ConsumerState<ExcerptShareBottomSheet> {
  final GlobalKey _cardKey = GlobalKey();

  set _template(ExcerptShareTemplateEnum template) {
    Prefs().excerptShareTemplate = template;
  }

  set _font(FontModel font) {
    Prefs().excerptShareFont = font;
  }

  ExcerptShareTemplateEnum get _template => Prefs().excerptShareTemplate;

  FontModel get _font => Prefs().excerptShareFont;

  set _colorIndex(int index) {
    Prefs().excerptShareColorIndex = index;
  }

  set _bgimgIndex(int index) {
    Prefs().excerptShareBgimgIndex = index;
  }

  Color get _textColor =>
      _colorSchemes[Prefs().excerptShareColorIndex]['text']!;

  Color get _backgroundColor =>
      _colorSchemes[Prefs().excerptShareColorIndex]['background']!;

  String? get _backgroundImage =>
      _backgroundImages[Prefs().excerptShareBgimgIndex];

  final List<Map<String, Color>> _colorSchemes = [
    {'text': Colors.black, 'background': Colors.white},
    {
      'text': const ui.Color.fromARGB(255, 246, 217, 149),
      'background': const ui.Color.fromARGB(255, 48, 44, 28)
    },
    {'text': Colors.black, 'background': Colors.amber.shade100},
    {'text': Colors.white, 'background': Colors.blueGrey.shade800},
    {'text': Colors.black, 'background': Colors.pink.shade50},
    {'text': Colors.white, 'background': Colors.indigo.shade900},
  ];

  final List<String?> _backgroundImages = [
    null,
    'assets/images/book_share/bg1.jpg',
    'assets/images/book_share/bg2.jpg',
    'assets/images/book_share/bg3.jpg',
    'assets/images/book_share/bg4.jpg',
    'assets/images/book_share/bg5.jpg',
    'assets/images/book_share/bg6.jpg',
    'assets/images/book_share/bg7.jpg',
  ];

  Future<Uint8List?> _captureCard() async {
    try {
      RenderRepaintBoundary boundary =
          _cardKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } catch (e) {
      if (mounted) AnxToast.show(L10n.of(context).commonFailed);
      AnxLog.severe('Capture card error: $e');
      return null;
    }
  }

  Future<void> _shareAsImage() async {
    final imageData = await _captureCard();
    if (imageData == null) return;

    final tempDir = (await getAnxTempDir()).path;
    final file = File('$tempDir/anx_excerpt_share.png');
    await file.writeAsBytes(imageData);

    await shareFile(file: file);
  }

  Future<void> _saveAsImage() async {
    final imageData = await withReaderLoading(
      context: context,
      label: L10n.of(context).commonSaving,
      run: _captureCard,
    );
    if (imageData == null) return;

    final fileName = 'AnxReader_${widget.bookTitle.replaceAll(' ', '_')}';
    await SaveImg.downloadImg(imageData, 'png', fileName);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = anx.AnxTheme.of(context);

    Widget choices(String label, int count, IndexedWidgetBuilder buildChoice) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(
                    fontSize: 13,
                    color: theme.secondary,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 7),
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: count,
                separatorBuilder: (_, __) => const SizedBox(width: 9),
                itemBuilder: buildChoice,
              ),
            ),
          ]),
        );

    Widget swatch({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      required Color color,
      String? image,
      Widget? child,
    }) =>
        anx.AnxPress(
          label: label,
          selected: selected,
          onTap: onTap,
          child: Container(
            width: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              image: image == null
                  ? null
                  : DecorationImage(
                      image: AssetImage(image), fit: BoxFit.cover),
              borderRadius: theme.corners(13),
              border: Border.all(
                  color: selected ? theme.accent : theme.line,
                  width: selected ? 2.5 : 1),
            ),
            child: child,
          ),
        );

    Widget action(String label, anx.AnxGlyph glyph, VoidCallback onTap) =>
        Expanded(
            child: anx.AnxPress(
                label: label,
                onTap: onTap,
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      anx.AnxLineIcon(glyph, size: 21, color: theme.accent),
                      const SizedBox(height: 5),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label,
                              style: TextStyle(
                                  fontSize: 13,
                                  color: theme.text,
                                  fontWeight: FontWeight.w500))),
                    ]))));

    return LayoutBuilder(
        builder: (context, box) => Column(children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: box.maxHeight * .38),
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 18),
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: ExcerptShareCard(
                      key: _cardKey,
                      bookTitle: widget.bookTitle,
                      author: widget.author,
                      excerpt: widget.excerpt,
                      chapter: widget.chapter,
                      template: _template,
                      font: _font,
                      textColor: _textColor,
                      backgroundColor: _backgroundColor,
                      backgroundImage: _backgroundImage,
                    ),
                  ),
                ),
              ),
              Expanded(
                  child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      choices(l10n.readingPageShareTemplate,
                          ExcerptShareTemplateEnum.values.length, (context, i) {
                        final template = ExcerptShareTemplateEnum.values[i];
                        return anx.AnxButton(
                            label: template.getL10n(context),
                            style: anx.AnxButtonStyle.secondary,
                            selected: template == _template,
                            onTap: () => setState(() => _template = template));
                      }),
                      AsyncSkeletonWrapper<List<FontModel>>(
                        asyncValue: ref.watch(fontListProvider),
                        skeleton: const SizedBox(
                            height: 68, child: ReaderSkeleton(lines: 2)),
                        builder: (fonts) =>
                            choices(l10n.readingPageShareFont, fonts.length,
                                (context, i) {
                          final font = fonts[i];
                          return anx.AnxButton(
                              label: font.label,
                              style: anx.AnxButtonStyle.secondary,
                              selected: font == _font,
                              onTap: () => setState(() => _font = font));
                        }),
                      ),
                      choices(l10n.readingPageShareColor, _colorSchemes.length,
                          (context, i) {
                        final scheme = _colorSchemes[i];
                        return swatch(
                          label: '${l10n.readingPageShareColor} ${i + 1}',
                          selected: i == Prefs().excerptShareColorIndex,
                          onTap: () => setState(() => _colorIndex = i),
                          color: scheme['background']!,
                          child: Text('Aa',
                              style: TextStyle(
                                  color: scheme['text'],
                                  fontWeight: FontWeight.bold)),
                        );
                      }),
                      choices(l10n.readingPageShareBackground,
                          _backgroundImages.length, (context, i) {
                        final image = _backgroundImages[i];
                        return swatch(
                          label: image == null
                              ? l10n.readingPageStyleNoBackgroundImage
                              : '${l10n.readingPageShareBackground} $i',
                          selected: i == Prefs().excerptShareBgimgIndex,
                          onTap: () => setState(() => _bgimgIndex = i),
                          color: theme.wash,
                          image: image,
                          child: image == null
                              ? anx.AnxLineIcon(anx.AnxGlyph.close,
                                  color: theme.secondary)
                              : null,
                        );
                      }),
                    ]),
              )),
              Divider(color: theme.line, height: 12),
              Row(children: [
                action(l10n.readingPageShareSave, anx.AnxGlyph.download,
                    _saveAsImage),
                action(l10n.readingPageShareShare, anx.AnxGlyph.share,
                    _shareAsImage),
                action(l10n.commonCopy, anx.AnxGlyph.copy, () {
                  Clipboard.setData(ClipboardData(text: widget.excerpt));
                  AnxToast.show(l10n.notesPageCopied);
                }),
              ]),
            ]));
  }
}

Future<void> showExcerptShareBottomSheet({
  required BuildContext context,
  required String bookTitle,
  required String author,
  required String excerpt,
  String? chapter,
}) async {
  await showReaderSheet<void>(
    context: context,
    initialHeight: .85,
    fill: true,
    builder: (context) => PointerInterceptor(
      child: ExcerptShareBottomSheet(
        bookTitle: bookTitle,
        author: author,
        excerpt: excerpt,
        chapter: chapter,
      ),
    ),
  );
}
