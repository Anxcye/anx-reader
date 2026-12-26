import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/save_file_to_download.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:saver_gallery/saver_gallery.dart';

class SaveImg {
  static Future<bool> requestStoragePer() async {
    await Permission.storage.request();
    PermissionStatus status = await Permission.storage.status;
    if (status == PermissionStatus.denied ||
        status == PermissionStatus.permanentlyDenied) {
      showReaderDialog(
        builder: (BuildContext context) {
          return ReaderDialog(
            title: Text(L10n.of(context).commonAttention),
            content: Text(L10n.of(context).storagePermissionDenied),
            actions: [
              ReaderDialogAction(
                primary: true,
                onPressed: () async {
                  Navigator.of(context).pop();
                  await openAppSettings();
                },
                label: L10n.of(context).gotoAuthorize,
              )
            ],
          );
        },
      );
      return false;
    } else {
      return true;
    }
  }

  static Future<bool> requestPhotoPer() async {
    await Permission.photos.request();
    PermissionStatus status = await Permission.photos.status;
    if (status == PermissionStatus.denied ||
        status == PermissionStatus.permanentlyDenied) {
      showReaderDialog(
        builder: (BuildContext context) {
          return ReaderDialog(
            title: Text(L10n.of(context).commonAttention),
            content: Text(L10n.of(context).galleryPermissionDenied),
            actions: [
              ReaderDialogAction(
                primary: true,
                onPressed: () async {
                  Navigator.of(context).pop();
                  await openAppSettings();
                },
                label: L10n.of(context).gotoAuthorize,
              )
            ],
          );
        },
      );
      return false;
    } else {
      return true;
    }
  }

  static Future<bool> saveImg(
    Uint8List img,
    String extension,
    String name,
  ) async {
    try {
      final result = await withReaderLoading(
          label: L10n.of(navigatorKey.currentContext!).commonSaving,
          run: () => SaverGallery.saveImage(
                img,
                fileName: '$name.$extension',
                skipIfExists: false,
                androidRelativePath: "Pictures/AnxReader",
              ));
      if (result.isSuccess) {
        AnxToast.show(
            '「${'$name.$extension'}」${L10n.of(navigatorKey.currentContext!).commonSaved}');
      } else {
        AnxToast.show(L10n.of(navigatorKey.currentContext!).commonFailed);
      }
      return result.isSuccess;
    } catch (err) {
      AnxToast.show(L10n.of(navigatorKey.currentContext!).commonFailed);
      AnxLog.severe("saveImage: saveImage error: $err");
      return false;
    }
  }

  static Future<bool> androidImgSaver(
    Uint8List img,
    String extension,
    String name,
  ) async {
    try {
      if (!AnxPlatform.isAndroid) return true;
      final deviceInfoPlugin = DeviceInfoPlugin();
      final deviceInfo = await deviceInfoPlugin.androidInfo;
      final sdkInt = deviceInfo.version.sdkInt;
      AnxLog.info('sdkInt: $sdkInt');

      if (sdkInt < 29) {
        if (!await requestStoragePer()) {
          return false;
        }
      }
      return await saveImg(img, extension, name);
    } catch (err) {
      AnxToast.show(L10n.of(navigatorKey.currentContext!).commonFailed);
      AnxLog.severe("saveImage: saveImage error: $err");
      return false;
    }
  }

  // windows just save the image to the download path
  static Future<bool> windowsImgSaver(
    Uint8List img,
    String extension,
    String name,
  ) async {
    String? path = await saveFileToDownload(
      bytes: img,
      fileName: '$name.$extension',
      mimeType: 'image/$extension',
    );
    if (path == null) {
      return false;
    }
    AnxToast.show(
        '「$name.$extension」${L10n.of(navigatorKey.currentContext!).commonSaved}');
    return true;
  }

  static Future<bool> iosImgSaver(
    Uint8List img,
    String extension,
    String name,
  ) async {
    return await saveImg(img, extension, name);
  }

  static Future<bool> downloadImg(
    Uint8List img,
    String extension,
    String name,
  ) async {
    String picName =
        "AnxReader_${name}_${DateTime.now().toString().replaceAll(RegExp(r'[- :]'), '').split('.').first}";
    switch (AnxPlatform.type) {
      case AnxPlatformEnum.android:
        return await androidImgSaver(img, extension, picName);
      case AnxPlatformEnum.windows:
      case AnxPlatformEnum.macos:
      case AnxPlatformEnum.linux:
        return await windowsImgSaver(img, extension, picName);
      case AnxPlatformEnum.ohos:
      case AnxPlatformEnum.ios:
        return await iosImgSaver(img, extension, name);
    }
  }
}
