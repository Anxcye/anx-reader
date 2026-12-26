import 'dart:io';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/save_file_to_download.dart';
import 'package:anx_reader/utils/get_path/log_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  List<String> logs = [];

  @override
  void initState() {
    initData();
    super.initState();
  }

  Future<void> initData() async {
    // 日志文件可能被另一个实例独占/不可读，读取失败不应把异常抛给全局错误处理
    List<String> loaded = [];
    try {
      final File logFile = await getLogFile();
      loaded = logFile.readAsLinesSync().reversed.toList();
    } catch (e) {
      AnxLog.info('LogPage: failed to read log file: $e');
    }
    if (!mounted) return;
    setState(() {
      logs = loaded;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.of(context).settingsAdvancedLog),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              initData();
            },
          ),
          IconButton(
              onPressed: () => showMoreAction(context),
              icon: const Icon(Icons.more_vert)),
        ],
      ),
      body: ListView(
        children: [for (final log in logs) logItem(log, context)],
      ),
    );
  }

  Future<void> showMoreAction(BuildContext context) async {
    final l10n = L10n.of(context);
    final choice = await showReaderDialog<String>(
      context: context,
      builder: (dialogContext) => ReaderDialog.options(
        title: Text(MaterialLocalizations.of(dialogContext).moreButtonTooltip),
        actions: [
          ReaderDialogAction(
            label: l10n.commonCancel,
            onPressed: () => Navigator.pop(dialogContext),
          ),
        ],
        children: [
          ui.AnxButton(
            label: l10n.settingsAdvancedLogClearLog,
            glyph: ui.AnxGlyph.trash,
            style: ui.AnxButtonStyle.secondary,
            onTap: () => Navigator.pop(dialogContext, 'clear'),
          ),
          const SizedBox(height: 10),
          ui.AnxButton(
            label: l10n.settingsAdvancedLogExportLog,
            glyph: ui.AnxGlyph.upload,
            style: ui.AnxButtonStyle.secondary,
            onTap: () => Navigator.pop(dialogContext, 'export'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'clear') await clearLog();
    if (choice == 'export') await exportLog();
  }

  Future<void> clearLog() async {
    AnxLog.clear();
    initData();
  }

  Future<void> exportLog() async {
    try {
      File logFile = await getLogFile();
      // SaveFileDialogParams params = SaveFileDialogParams(
      //   sourceFilePath: logFile.path,
      // );
      // await FlutterFileDialog.saveFile(params: params);
      String fileName =
          'AnxReader-Log-${DateTime.now().year}-${DateTime.now().month}-${DateTime.now().day}.txt';
      String? filePath = await saveFileToDownload(
          bytes: await logFile.readAsBytes(),
          fileName: fileName,
          mimeType: 'text/plain');

      AnxToast.show("saved $filePath");
    } catch (e) {
      // 日志文件不可读（被占用/无权限）时给出提示即可，不要抛出异常
      AnxLog.info('LogPage: failed to export log file: $e');
      AnxToast.show('Failed to export log: $e');
    }
  }
}

Widget logItem(String logStr, BuildContext context) {
  final log = AnxLog.parse(logStr);
  return SelectionArea(
      child: Container(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 1, 8, 1),
          decoration: BoxDecoration(
            color: log.color,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(log.level.name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ),
        Text(log.time.toString()),
        const SizedBox(height: 5),
        Text(log.message),
        Row(
          children: [
            const Spacer(),
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: logStr));
              },
              child: Text(L10n.of(context).commonCopy),
            ),
          ],
        ),
        const Divider(),
      ],
    ),
  ));
}
