import 'dart:io';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

Future<void> shareFile({
  File? file,
  String? filePath,
  String? title,
}) async {
  if (filePath == null && file == null) {
    return;
  }
  filePath ??= file?.path;

  final box = navigatorKey.currentContext!.findRenderObject() as RenderBox?;
  await withReaderLoading(
    label: L10n.of(navigatorKey.currentContext!).shareFile,
    run: () => SharePlus.instance.share(ShareParams(
      title: title ?? filePath?.split('/').last ?? 'file',
      files: [XFile(filePath ?? '')],
      sharePositionOrigin: box!.localToGlobal(Offset.zero) & box.size,
    )),
  );
}
