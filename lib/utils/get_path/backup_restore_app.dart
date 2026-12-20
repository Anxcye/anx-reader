import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<BackupRestore> backupRestoreForStorage() async {
  final usesFfi =
      AnxPlatform.isWindows || AnxPlatform.isLinux || AnxPlatform.isIOS;
  if (usesFfi) sqfliteFfiInit();
  return BackupRestore(
    container: await getAnxStorageContainerPath(),
    factory: usesFfi ? databaseFactoryFfi : databaseFactory,
    databaseVersion: currentDbVersion,
    upgradeDatabase: (db, from, to, root) =>
        DBHelper().onUpgradeDatabase(db, from, to, stagedBackupRoot: root),
  );
}

bool startupBackupRestoreFailed = false;

Future<void> activateQueuedBackup() async {
  try {
    final restore = await backupRestoreForStorage();
    final result = await restore.activateQueued(
      applyPreferences: Prefs().applyPrefsBackupMap,
    );
    startupBackupRestoreFailed = result.failed;
    if (result.activated) invalidateDocumentsPathCache();
  } catch (e) {
    startupBackupRestoreFailed = true;
    debugPrint('Could not finish backup restore: ${e.runtimeType}');
  }
}
