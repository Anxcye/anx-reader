import 'dart:io';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:flutter/material.dart';
import 'package:anx_platform_plugins/anx_platform_plugins.dart' as plugins;

Future<void> shareFile({File? file, String? filePath, String? title}) async {
  if (filePath == null && file == null) {
    return;
  }
  final path = filePath ?? file!.path;

  final box = navigatorKey.currentContext!.findRenderObject() as RenderBox?;
  await withReaderLoading(
    label: L10n.of(navigatorKey.currentContext!).shareFile,
    run: () => plugins.shareBookFile(
      path,
      title ?? path.split('/').last,
      box!.localToGlobal(Offset.zero) & box.size,
    ),
  );
}
