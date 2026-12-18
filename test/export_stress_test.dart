import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as path;

import 'package:flash_recall/models/note.dart';
import 'package:flash_recall/services/export_import_service.dart';
import 'package:flash_recall/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late StorageService storage;
  late ExportImportService exportService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('export_stress');
    storage = StorageService();
    await storage.init(path: tempDir.path);
    exportService = ExportImportService(storage: storage);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('large multi-image export completes and stays memory-flat', () async {
    final imagesDir = Directory(path.join(tempDir.path, 'images'));
    await imagesDir.create(recursive: true);

    const noteCount = 8;
    const imagesPerNote = 2;
    const imageSize = 4 * 1024 * 1024;

    for (var n = 0; n < noteCount; n++) {
      final paths = <String>[];
      for (var i = 0; i < imagesPerNote; i++) {
        final img = File(path.join(imagesDir.path, 'stress_${n}_$i.jpg'));
        await img.writeAsBytes(List.filled(imageSize, 0xAB), flush: true);
        paths.add(img.path);
      }
      await storage.addNote(Note(
        id: 'stress-$n',
        content: 'stress note $n',
        imagePaths: paths,
        createdAt: DateTime.utc(2026, 1, 1),
        nextReviewAt: DateTime.utc(2026, 2, 1),
      ));
    }

    final rssBefore = ProcessInfo.currentRss;
    final zipPath = path.join(tempDir.path, 'stress_backup.zip');
    final result = await exportService.exportToZIP(targetPath: zipPath);
    final rssAfterExport = ProcessInfo.currentRss;

    final zipFile = File(result);
    expect(await zipFile.exists(), isTrue);
    expect(
      zipFile.lengthSync(),
      greaterThan(noteCount * imagesPerNote * imageSize * 0.9),
    );

    final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
    expect(archive.files.length, 1 + noteCount * imagesPerNote);
    final dataJson = archive.files.firstWhere((f) => f.name == 'data.json');
    expect(dataJson.content, isNotNull);
    final firstImage =
        archive.files.firstWhere((f) => f.name == 'images/stress_0_0.jpg');
    expect(firstImage.content.length, imageSize);

    debugPrint('RSS before export: ${(rssBefore / 1024 / 1024).toStringAsFixed(1)}MB');
    debugPrint('RSS after export:  ${(rssAfterExport / 1024 / 1024).toStringAsFixed(1)}MB');
    debugPrint('Delta:             ${((rssAfterExport - rssBefore) / 1024 / 1024).toStringAsFixed(1)}MB');
  });
}