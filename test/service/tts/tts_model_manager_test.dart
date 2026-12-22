import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/tts/local/tts_model_manager.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Mirrors the instance-state shape of TtsModelManager (holding an unsendable
/// Completer inside an instance field) to verify that calling
/// `extractTarBz2InIsolate` from an instance method never captures `this`.
class _UnsendableHolder {
  final Completer<void> unsendable = Completer<void>();

  Future<void> runExtraction(String archivePath, String destDir) async {
    await TtsModelManager.extractTarBz2InIsolate(archivePath, destDir);
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('anx_tts_model_mgr_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('extractTarBz2InIsolate extracts nested files safely from an isolate',
      () async {
    final tokensBytes = utf8.encode('a 0\nb 1\n');
    final modelBytes = [0x08, 0x07, 0x06, 0x05];
    final evilBytes = utf8.encode('should-not-escape');

    final archive = Archive()
      ..addFile(ArchiveFile('kokoro-test/tokens.txt', tokensBytes.length, tokensBytes))
      ..addFile(ArchiveFile('kokoro-test/model.int8.onnx', modelBytes.length, modelBytes))
      ..addFile(ArchiveFile('../evil_zip_slip.txt', evilBytes.length, evilBytes));

    final tarBytes = TarEncoder().encode(archive);
    final bz2Bytes = BZip2Encoder().encode(tarBytes);

    final archivePath = p.join(tempDir.path, 'kokoro.tar.bz2.part');
    await File(archivePath).writeAsBytes(bz2Bytes, flush: true);

    final destDir = Directory(p.join(tempDir.path, 'extracted'));
    await destDir.create(recursive: true);

    final holder = _UnsendableHolder();
    await holder.runExtraction(archivePath, destDir.path);

    final tokensFile = File(p.join(destDir.path, 'kokoro-test', 'tokens.txt'));
    final modelFile =
        File(p.join(destDir.path, 'kokoro-test', 'model.int8.onnx'));
    final escapedFile = File(p.join(tempDir.path, 'evil_zip_slip.txt'));

    expect(await tokensFile.exists(), isTrue);
    expect(await tokensFile.readAsString(), 'a 0\nb 1\n');
    expect(await modelFile.exists(), isTrue);
    expect(await modelFile.readAsBytes(), [0x08, 0x07, 0x06, 0x05]);
    expect(await escapedFile.exists(), isFalse);
    expect(await File('$archivePath.tar').exists(), isFalse);
  });
}
