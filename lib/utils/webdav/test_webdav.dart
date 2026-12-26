import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/enums/sync_trigger.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/service/sync/sync_connection_tester.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<bool> testEnableWebdav() async {
  final webdavInfo = Prefs().getSyncInfo(SyncProtocol.webdav);
  if (webdavInfo['url'] != null &&
      webdavInfo['username'] != null &&
      webdavInfo['password'] != null) {
    final result = await SyncConnectionTester.testConnection(
      protocol: SyncProtocol.webdav,
      config: {
        'url': webdavInfo['url'],
        'username': webdavInfo['username'],
        'password': webdavInfo['password'],
      },
    );
    if (result.isSuccess) {
      return true;
    } else {
      AnxToast.show(
          L10n.of(navigatorKey.currentContext!).webdavConnectionFailed);
    }
  } else {
    AnxToast.show(L10n.of(navigatorKey.currentContext!).webdavSetInfoFirst);
  }
  return false;
}

Future<void> chooseDirection(WidgetRef ref) async {
  final direction = await showReaderDialog<SyncDirection>(
    builder: (context) {
      final l10n = L10n.of(context);
      return ReaderDialog.options(
        title: Text(l10n.webdavChoose_Sources),
        actions: [
          ReaderDialogAction(
            label: l10n.commonCancel,
            onPressed: () => Navigator.pop(context),
          ),
        ],
        children: [
          ui.AnxButton(
            label: l10n.webdavUpload,
            glyph: ui.AnxGlyph.cloudUp,
            style: ui.AnxButtonStyle.secondary,
            onTap: () => Navigator.pop(context, SyncDirection.upload),
          ),
          const SizedBox(height: 12),
          ui.AnxButton(
            label: l10n.webdavDownload,
            glyph: ui.AnxGlyph.cloudDown,
            style: ui.AnxButtonStyle.secondary,
            onTap: () => Navigator.pop(context, SyncDirection.download),
          ),
        ],
      );
    },
  );
  if (direction != null && ref.context.mounted) {
    await Sync().syncData(direction, ref, trigger: SyncTrigger.manual);
  }
}
