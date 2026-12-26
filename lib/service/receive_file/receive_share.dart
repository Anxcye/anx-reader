import 'dart:io';

import 'package:anx_platform_plugins/anx_platform_plugins.dart' as plugins;
import 'package:anx_reader/main.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void receiveShareIntent(WidgetRef ref) {
  Future<void> handleShare(List<String> paths) async {
    final context = navigatorKey.currentContext;
    if (paths.isEmpty || context == null || !context.mounted) return;
    importBookList(paths.map(File.new).toList(), context, ref);
    await plugins.resetInitialSharedBookPaths();
  }

  void onError(Object error) {
    AnxLog.severe('share: Receive share intent: $error');
  }

  plugins.sharedBookPaths.listen(handleShare, onError: onError);
  plugins.initialSharedBookPaths().then(handleShare, onError: onError);
}
