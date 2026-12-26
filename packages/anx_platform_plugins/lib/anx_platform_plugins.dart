import 'dart:typed_data';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:share_handler/share_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

List<String> _paths(SharedMedia? media) => [
      for (final attachment in media?.attachments ?? [])
        if (attachment != null && attachment.path.isNotEmpty) attachment.path,
    ];

Stream<List<String>> get sharedBookPaths =>
    ShareHandlerPlatform.instance.sharedMediaStream.map(_paths);

Future<List<String>> initialSharedBookPaths() async =>
    _paths(await ShareHandlerPlatform.instance.getInitialSharedMedia());

Future<void> resetInitialSharedBookPaths() async =>
    ShareHandlerPlatform.instance.resetInitialSharedMedia();

Future<void> shareBookFile(String path, String title, Rect origin) async {
  await SharePlus.instance.share(
    ShareParams(
      title: title,
      files: [XFile(path)],
      sharePositionOrigin: origin,
    ),
  );
}

Future<bool> isWifiConnected() async =>
    (await Connectivity().checkConnectivity()).contains(
      ConnectivityResult.wifi,
    );

Future<void> setScreenAwake(bool enabled) =>
    enabled ? WakelockPlus.enable() : WakelockPlus.disable();

Source bytesAudioSource(Uint8List bytes) =>
    BytesSource(bytes, mimeType: 'audio/mp3');
