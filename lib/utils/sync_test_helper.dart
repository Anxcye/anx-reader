import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/service/sync/sync_connection_tester.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:flutter/material.dart';

class SyncTestHelper {
  /// Handle simple connection test (ping only)
  static Future<void> handleTestConnection(
    BuildContext context, {
    required SyncProtocol protocol,
    required Map<String, dynamic> config,
    VoidCallback? onTestStart,
    Function(bool success, String message)? onTestComplete,
  }) async {
    onTestStart?.call();

    try {
      final result = await withReaderLoading(
        context: context,
        label: L10n.of(context).testingConnection,
        run: () => SyncConnectionTester.testConnection(
            protocol: protocol, config: config),
      );

      _showTestResult(navigatorKey.currentContext!, result);

      onTestComplete?.call(result.isSuccess, result.message);
    } catch (e) {
      final result = SyncTestResult.failure(
          L10n.of(navigatorKey.currentContext!)
                  .unknownErrorWhenTestingConnection +
              e.toString());
      _showTestResult(navigatorKey.currentContext!, result);

      onTestComplete?.call(false, result.message);
    }
  }

  /// Handle full connection test (create, upload, download, delete)
  static Future<void> handleFullTestConnection(
    BuildContext context, {
    required SyncProtocol protocol,
    required Map<String, dynamic> config,
    VoidCallback? onTestStart,
    Function(bool success, String message)? onTestComplete,
  }) async {
    onTestStart?.call();

    try {
      final result = await withReaderLoading(
        context: context,
        label: L10n.of(context).testingConnection,
        run: () => SyncConnectionTester.testFullConnection(
            protocol: protocol, config: config),
      );

      _showTestResult(navigatorKey.currentContext!, result);

      onTestComplete?.call(result.isSuccess, result.message);
    } catch (e) {
      final result = SyncTestResult.failure(
          L10n.of(navigatorKey.currentContext!)
                  .unknownErrorWhenTestingConnection +
              e.toString());
      _showTestResult(navigatorKey.currentContext!, result);

      onTestComplete?.call(false, result.message);
    }
  }

  static void _showTestResult(BuildContext context, SyncTestResult result) {
    if (result.isSuccess) {
      showReaderDialog(
        context: context,
        builder: (context) => ReaderDialog(
          title: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.green),
              const SizedBox(width: 8),
              Text(L10n.of(context).commonSuccess),
            ],
          ),
          content: Text(result.message),
          actions: [
            ReaderDialogAction(
              primary: true,
              onPressed: () => Navigator.of(context).pop(),
              label: L10n.of(context).commonOk,
            ),
          ],
        ),
      );
    } else {
      showReaderDialog(
        context: context,
        builder: (context) => ReaderDialog(
          title: Row(
            children: [
              const Icon(Icons.error, color: Colors.red),
              const SizedBox(width: 8),
              Text(L10n.of(context).commonFailed),
            ],
          ),
          content: Text(result.message),
          actions: [
            ReaderDialogAction(
              primary: true,
              onPressed: () => Navigator.of(context).pop(),
              label: L10n.of(context).commonOk,
            ),
          ],
        ),
      );
    }
  }
}
