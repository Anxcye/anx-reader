import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/service/sync/sync_client_factory.dart';
import 'package:anx_reader/utils/get_path/backup_restore_app.dart';
import 'package:anx_reader/utils/get_path/databases_path.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/get_path/storage_migration.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/save_file_to_download.dart';
import 'package:anx_reader/utils/sync_test_helper.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/utils/webdav/test_webdav.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:anx_reader/widgets/settings/webdav_switch.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

const String _prefsBackupFileName = 'anx_shared_prefs.json';

class SyncSetting extends ConsumerStatefulWidget {
  const SyncSetting({super.key});

  @override
  ConsumerState<SyncSetting> createState() => _SyncSettingState();
}

class _SyncSettingState extends ConsumerState<SyncSetting> {
  bool _exporting = false;
  @override
  Widget build(BuildContext context) {
    return settingsSections(
      sections: [
        SettingsSection(
          title: Text(L10n.of(context).settingsSyncWebdav),
          tiles: [
            webdavSwitch(context, setState, ref),
            SettingsTile.navigation(
              title: Text(L10n.of(context).settingsSyncWebdav),
              leading: const Icon(Icons.cloud),
              value: Text(
                Prefs().getSyncInfo(SyncProtocol.webdav)['url'] ?? 'Not set',
              ),
              // enabled: Prefs().webdavStatus,
              onPressed: (context) async {
                showWebdavDialog(context);
              },
            ),
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 20, 10),
                child: GestureDetector(
                  onTap: () async {
                    if (!await launchUrl(
                          Uri.parse('https://anx.anxcye.com/docs/sync/webdav'),
                          mode: LaunchMode.externalApplication,
                        ) &&
                        context.mounted) {
                      AnxToast.show(L10n.of(context).commonFailed);
                    }
                  },
                  child: Text(
                    L10n.of(context).settingsNarrateClickForHelp,
                    style: TextStyle(
                      color: Theme.of(context).primaryColor,
                      decoration: TextDecoration.underline,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
            SettingsTile.navigation(
              title: Text(L10n.of(context).settingsSyncWebdavSyncNow),
              leading: const Icon(Icons.sync_alt),
              // value: Text(Prefs().syncDirection),
              enabled: Prefs().webdavStatus,
              onPressed: (context) {
                chooseDirection(ref);
              },
            ),
            SettingsTile.switchTile(
              title: Text(L10n.of(context).webdavOnlyWifi),
              leading: const Icon(Icons.wifi),
              initialValue: Prefs().onlySyncWhenWifi,
              onToggle: (bool value) {
                setState(() {
                  Prefs().onlySyncWhenWifi = value;
                });
              },
            ),
            SettingsTile.switchTile(
              title: Text(L10n.of(context).settingsSyncCompletedToast),
              leading: const Icon(Icons.notifications),
              initialValue: Prefs().syncCompletedToast,
              onToggle: (bool value) {
                setState(() {
                  Prefs().syncCompletedToast = value;
                });
              },
            ),
            SettingsTile.switchTile(
              title: Text(L10n.of(context).settingsSyncAutoSync),
              leading: const Icon(Icons.sync),
              initialValue: Prefs().autoSync,
              enabled: Prefs().webdavStatus,
              onToggle: (bool value) {
                setState(() {
                  Prefs().autoSync = value;
                });
              },
            ),
            SettingsTile.navigation(
              title: Text(L10n.of(context).restoreBackup),
              leading: const Icon(Icons.restore),
              onPressed: (context) {
                ref.read(syncProvider.notifier).showBackupManagementDialog();
              },
            ),
          ],
        ),
        SettingsSection(
          title: Text(L10n.of(context).exportAndImport),
          tiles: [
            SettingsTile.navigation(
              title: Text(L10n.of(context).exportAndImportExport),
              leading: const Icon(Icons.cloud_upload),
              onPressed: (context) {
                exportData(context);
              },
            ),
            SettingsTile.navigation(
              title: Text(L10n.of(context).exportAndImportImport),
              leading: const Icon(Icons.cloud_download),
              onPressed: (context) {
                importData();
              },
            ),
          ],
        ),
      ],
    );
  }

  Future<void> exportData(BuildContext context) async {
    AnxLog.info('exportData: start');
    if (!mounted || _exporting) return;
    _exporting = true;
    final l10n = L10n.of(context);
    try {
      if (hasPendingStorageMigration) {
        throw StateError('Restart Anx Reader to finish moving its storage');
      }
      // Preferences and platform path providers are only safe on the main
      // isolate. Resolve them before dispatching the ZIP writer.
      final tempDir = await getAnxTempDir();
      final documentsPath = await getAnxDocumentsPath();
      final databasesDirPath = (await getAnxDataBasesDir()).path;
      final preferences = await Prefs().buildPrefsBackupMap();
      if (!mounted || !context.mounted) return;
      final filePath = await exportBackupToDestination(
        tempDir: tempDir,
        documentsPath: documentsPath,
        databasesDirPath: databasesDirPath,
        preferences: preferences,
        ohos: AnxPlatform.isOhos,
        prepare: (run) => withReaderLoading(
          context: context,
          label: l10n.exporting,
          run: run,
        ),
        save: (file) async {
          if (!mounted) return null;
          final now = DateTime.now();
          final fileName =
              'AnxReader-Backup-${now.year}-${now.month}-${now.day}-${now.microsecondsSinceEpoch}-v3.zip';
          return saveFileToDownload(
            sourceFilePath: file.path,
            fileName: fileName,
            mimeType: 'application/zip',
          );
        },
      );
      if (!mounted) return;
      if (filePath != null) {
        AnxLog.info('exportData: Saved to: $filePath');
        AnxToast.show(l10n.exportTo(filePath));
      } else {
        AnxLog.info('exportData: Cancelled');
        AnxToast.show(l10n.commonCanceled);
      }
    } catch (e, stackTrace) {
      AnxLog.warning('exportData: failed', e, stackTrace);
      if (mounted) AnxToast.show('${l10n.commonFailed}: $e');
    } finally {
      _exporting = false;
    }
  }

  Future<void> importData() async {
    AnxLog.info('importData: start');
    if (!mounted) return;

    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );

    if (result == null) {
      return;
    }

    String? filePath = result.files.single.path;
    if (filePath == null) {
      AnxLog.info('importData: cannot get file path');
      AnxToast.show(
        L10n.of(navigatorKey.currentContext!).importCannotGetFilePath,
      );
      return;
    }

    File zipFile = File(filePath);
    if (!await zipFile.exists()) {
      AnxLog.info('importData: zip file not found');
      AnxToast.show(
        L10n.of(navigatorKey.currentContext!).importCannotGetFilePath,
      );
      return;
    }
    if (!mounted) return;

    try {
      if (hasPendingStorageMigration) {
        throw StateError('Restart Anx Reader to finish moving its storage');
      }
      await withReaderLoading(
        context: context,
        label: L10n.of(context).importing,
        run: () async => (await backupRestoreForStorage()).queue(zipFile),
      );
      if (!mounted) return;
      AnxToast.show(L10n.of(context).importQueuedRestartApp);
    } catch (e) {
      AnxLog.info('Import could not be prepared: ${e.runtimeType}');
      if (mounted) AnxToast.show(L10n.of(context).importFailed(e.toString()));
    }
  }
}

/// Owns only a fresh operation directory below the app cache. The saver is
/// called after the loading route has closed and may cancel or throw. In all
/// cases remove the temporary preferences and ZIP, never the source library.
Future<String?> exportBackupToDestination({
  required Directory tempDir,
  required String documentsPath,
  required String databasesDirPath,
  required Map<String, dynamic> preferences,
  required bool ohos,
  required Future<String?> Function(File) save,
  Future<File> Function(Future<File> Function())? prepare,
}) async {
  final operation = await tempDir.createTemp('anx-export-');
  try {
    Future<File> build() async {
      final prefs = File(
        '${operation.path}${Platform.pathSeparator}$_prefsBackupFileName',
      );
      await prefs.writeAsString(jsonEncode(preferences), flush: true);
      return File(
        await compute(createZipFile, {
          'tempDirPath': operation.path,
          'documentsPath': documentsPath,
          'databasesDirPath': databasesDirPath,
          'prefsBackupFilePath': prefs.path,
          'ohos': ohos.toString(),
        }),
      );
    }

    final zip = await (prepare == null ? build() : prepare(build));
    if (!await zip.exists()) {
      throw const FileSystemException('Backup archive was not created');
    }
    return await save(zip);
  } finally {
    try {
      await operation.delete(recursive: true);
    } on FileSystemException catch (e) {
      AnxLog.warning('Could not remove temporary backup', e);
    }
  }
}

/// Runs in a background isolate, so it only uses explicit paths and no
/// preferences or platform plugins. The caller owns and removes its work dir.
Future<String> createZipFile(Map<String, String> params) async {
  final prefsBackupFile = File(params['prefsBackupFilePath']!);
  final zipPath = '${params['tempDirPath']}${Platform.pathSeparator}backup.zip';
  final docPath = params['documentsPath']!;
  final dbDir = Directory(params['databasesDirPath']!);
  final dbFile = File('${dbDir.path}${Platform.pathSeparator}app_database.db');
  if (!await dbFile.exists()) {
    throw const FileSystemException('Backup database is missing');
  }

  final encoder = ZipFileEncoder();
  encoder.create(zipPath);
  var closed = false;
  try {
    if (params['ohos'] == 'true') {
      // OHOS uses a system-managed location; preserve the existing portable
      // archive layout rather than exposing other system database files.
      await encoder.addFile(dbFile, 'databases/app_database.db');
    } else {
      await encoder.addDirectory(dbDir);
    }

    for (final dir in [
      getFileDir(path: docPath),
      getCoverDir(path: docPath),
      getFontDir(path: docPath),
      getBgimgDir(path: docPath),
    ]) {
      await encoder.addDirectory(dir);
    }
    await encoder.addFile(prefsBackupFile, _prefsBackupFileName);
    await encoder.close();
    closed = true;
    return zipPath;
  } finally {
    if (!closed) {
      // Best effort release of the encoder/OS file handle, especially on
      // Windows where an open handle otherwise blocks cleanup on failure.
      try {
        await encoder.close();
      } catch (_) {
        // Preserve the original archive error.
      }
      try {
        await File(zipPath).delete();
      } on FileSystemException {
        // The operation owner retries cleanup of its temporary directory.
      }
    }
  }
}

Future<void> showWebdavDialog(BuildContext context) {
  final l10n = L10n.of(context);
  final saved = Prefs().getSyncInfo(SyncProtocol.webdav);
  final config = {
    for (final key in ['url', 'username', 'password'])
      key: saved[key]?.toString() ?? '',
  };
  Map<String, String> values() => {
        ...config,
        'url': config['url']?.trim() ?? '',
      };
  Widget field(String key, String label) => ui.AnxTextFormField(
        label: label,
        initialValue: config[key] ?? '',
        obscureText: key == 'password',
        keyboardType: key == 'url' ? TextInputType.url : null,
        onChanged: (text) => config[key] = text,
      );
  return showReaderDialog<void>(
    context: context,
    builder: (context) => ReaderDialog(
      title: Text(l10n.settingsSyncWebdav),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field('url', l10n.settingsSyncWebdavUrl),
          const SizedBox(height: 6),
          Text(
            l10n.settingsSyncWebdavUrlHint,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          field('username', l10n.settingsSyncWebdavUsername),
          const SizedBox(height: 16),
          field('password', l10n.settingsSyncWebdavPassword),
        ],
      ),
      actions: [
        ReaderDialogAction(
          label: l10n.settingsSyncWebdavTestConnection,
          onPressed: () => SyncTestHelper.handleFullTestConnection(
            context,
            protocol: SyncProtocol.webdav,
            config: values(),
          ),
        ),
        ReaderDialogAction(
          label: l10n.commonSave,
          primary: true,
          onPressed: () {
            Prefs().setSyncInfo(SyncProtocol.webdav, {...saved, ...values()});
            SyncClientFactory.initializeCurrentClient();
            Navigator.pop(context);
          },
        ),
      ],
    ),
  );
}
