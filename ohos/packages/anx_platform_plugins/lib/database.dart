import 'package:sqflite/sqflite.dart';

export 'package:sqflite/sqflite.dart';

// OHOS uses the native sqflite implementation. Only the standard desktop/iOS
// code paths may use these interfaces; fail explicitly if called by mistake.
void sqfliteFfiInit() =>
    throw UnsupportedError('Desktop FFI SQLite is unavailable on HarmonyOS');

DatabaseFactory get databaseFactoryFfi =>
    throw UnsupportedError('Desktop FFI SQLite is unavailable on HarmonyOS');
