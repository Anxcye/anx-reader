import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus_ohos/wakelock_plus_ohos.dart';

List<String> _paths(List<SharedMediaFile> media) {
  final paths = <String>[];
  for (final item in media) {
    var path = item.path.trim();
    if (path.isEmpty && item.uri != null) {
      final uri = Uri.tryParse(item.uri!.trim());
      if (uri != null && uri.scheme == 'file') {
        try {
          path = uri.authority.isNotEmpty ? uri.path : uri.toFilePath();
        } on UnsupportedError {
          continue;
        } on ArgumentError {
          continue;
        }
      }
    }
    if (path.isEmpty) continue;
    if (!File(path).existsSync() && path.startsWith('/docs/')) {
      path = path.substring('/docs'.length);
    }
    if (File(path).existsSync()) paths.add(path);
  }
  return paths;
}

Stream<List<String>> get sharedBookPaths =>
    ReceiveSharingIntent.instance.getMediaStream().map(_paths);

Future<List<String>> initialSharedBookPaths() async =>
    _paths(await ReceiveSharingIntent.instance.getInitialMedia());

Future<void> resetInitialSharedBookPaths() async =>
    ReceiveSharingIntent.instance.reset();

Future<void> shareBookFile(String path, String title, Rect origin) async {
  await Share.shareXFiles(
    [XFile(path)],
    subject: title,
    sharePositionOrigin: origin,
  );
}

Future<bool> isWifiConnected() async =>
    await Connectivity().checkConnectivity() == ConnectivityResult.wifi;

Future<void> setScreenAwake(bool enabled) =>
    enabled ? WakelockPlus.enable() : WakelockPlus.disable();

Source bytesAudioSource(Uint8List bytes) => BytesSource(bytes);
