import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as path;

import 'package:flash_recall/models/note.dart';
import 'package:flash_recall/services/export_import_service.dart';
import 'package:flash_recall/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Directory appDocsDir;
  late StorageService storage;
  late ExportImportService exportService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('export_test');
    appDocsDir = Directory(path.join(tempDir.path, 'appdocs'));

    // Mock path_provider so image restoration writes inside the temp dir.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return appDocsDir.path;
        }
        return null;
      },
    );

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

  /// Builds a ZIP with the given data.json content and optional image files.
  Future<List<int>> buildZip({
    required Map<String, dynamic> data,
    Map<String, List<int>> images = const {},
  }) async {
    final jsonBytes = utf8.encode(jsonEncode(data));
    final archive = Archive()
      ..addFile(ArchiveFile('data.json', jsonBytes.length, jsonBytes));
    for (final entry in images.entries) {
      archive.addFile(
          ArchiveFile('images/${entry.key}', entry.value.length, entry.value));
    }
    return ZipEncoder().encode(archive)!;
  }

  test('v3 export/import round trip preserves notes, images and settings',
      () async {
    final imagesDir = Directory(path.join(tempDir.path, 'images'));
    await imagesDir.create(recursive: true);
    final img = File(path.join(imagesDir.path, 'note_1.jpg'));
    await img.writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);

    await storage.setDailyGoal(30);
    await storage.setGrowthMultiplier(1.8);
    await storage.setCalendarDayScheduling(true);
    await storage.setAccentColorIndex(3);

    await storage.addNote(Note(
      id: 'n1',
      content: 'hello',
      imagePaths: [img.path],
      createdAt: DateTime.utc(2026, 1, 1),
      lastReviewedAt: DateTime.utc(2026, 1, 15),
      nextReviewAt: DateTime.utc(2026, 2, 1),
      stage: 4,
      totalQ: 9,
      tags: ['a', 'b'],
      reviewHistory: [
        ReviewRecord(at: DateTime.utc(2026, 1, 15), quality: 4),
      ],
    ));

    final zipPath = path.join(tempDir.path, 'backup.zip');
    await exportService.exportToZIP(targetPath: zipPath);

    // Replace mode: import wipes existing data (and its images) first.
    final result =
        await exportService.importFromZIP(zipPath, mergeMode: false);
    expect(result.success, isTrue);
    expect(result.importedCount, 1);
    expect(result.updatedCount, 0);

    // The original image was deleted by replace mode...
    expect(await img.exists(), isFalse);

    // ...and a restored copy exists and is referenced by the imported note.
    final note = storage.getNote('n1')!;
    expect(note.content, 'hello');
    expect(note.stage, 4);
    expect(note.totalQ, 9);
    expect(note.tags, ['a', 'b']);
    expect(note.reviewHistory.length, 1);
    expect(note.reviewHistory.first.quality, 4);
    expect(note.imagePaths.length, 1);
    expect(await File(note.imagePaths.single).exists(), isTrue);

    // Settings restored.
    expect(storage.getDailyGoal(), 30);
    expect(storage.getGrowthMultiplier(), 1.8);
    expect(storage.isCalendarDayScheduling(), isTrue);
    expect(storage.getAccentColorIndex(), 3);
  });

  test('legacy v2 backup imports leniently', () async {
    final zipPath = path.join(tempDir.path, 'legacy.zip');
    await File(zipPath).writeAsBytes(await buildZip(data: {
      'version': '2.0',
      'exportedAt': '2026-01-01T00:00:00.000Z',
      'settings': {
        'dailyGoal': 25, // int where v3 writes double
        'growthMultiplier': 3, // int where v3 writes double
        'darkMode': true,
      },
      'notes': [
        {
          'id': 'legacy-1',
          'content': 'old note',
          'imagePaths': <String>[],
          'createdAt': '2026-01-01T00:00:00.000Z',
          'lastReviewedAt': null,
          'nextReviewAt': '2026-02-01T00:00:00.000Z',
          'reviewCount': 2,
          'easeFactor': 2.5, // removed in v3, must be ignored
          'interval': 3.0, // removed in v3, must be ignored
          'status': 'reviewed', // removed in v3, must be ignored
          'tags': ['t1'],
          'reviewHistory': <Map<String, dynamic>>[],
        },
      ],
    }));

    final result = await exportService.importFromZIP(zipPath);
    expect(result.success, isTrue);
    expect(result.importedCount, 1);

    expect(storage.getDailyGoal(), 25);
    expect(storage.getGrowthMultiplier(), 3.0);
    // calendarDayScheduling / accentColorIndex absent -> keep defaults.
    expect(storage.isCalendarDayScheduling(), isFalse);
    expect(storage.getAccentColorIndex(), 0);
    // darkMode is deliberately not imported (device preference).
    expect(storage.isDarkMode(), isFalse);

    final note = storage.getNote('legacy-1')!;
    expect(note.content, 'old note');
    expect(note.stage, 1);
    expect(note.reviewCount, 2);
  });

  test('merge mode prefers the newer note version', () async {
    await storage.addNote(Note(
      id: 'm1',
      content: 'old version',
      createdAt: DateTime.utc(2026, 1, 1),
      lastReviewedAt: DateTime.utc(2026, 1, 1),
      nextReviewAt: DateTime.utc(2026, 2, 1),
    ));

    final zipPath = path.join(tempDir.path, 'merge.zip');
    await File(zipPath).writeAsBytes(await buildZip(data: {
      'version': '3.0',
      'settings': <String, dynamic>{},
      'notes': [
        {
          'id': 'm1',
          'content': 'newer version',
          'imagePaths': <String>[],
          'createdAt': '2026-01-01T00:00:00.000Z',
          'lastReviewedAt': '2026-06-01T00:00:00.000Z',
          'nextReviewAt': '2026-07-01T00:00:00.000Z',
        },
        {
          'id': 'm2',
          'content': 'brand new',
          'imagePaths': <String>[],
          'createdAt': '2026-03-01T00:00:00.000Z',
          'nextReviewAt': '2026-04-01T00:00:00.000Z',
        },
      ],
    }));

    final result = await exportService.importFromZIP(zipPath); // merge default
    expect(result.success, isTrue);
    expect(result.importedCount, 1); // m2
    expect(result.updatedCount, 1); // m1 newer
    expect(storage.getNote('m1')!.content, 'newer version');
    expect(storage.getNote('m2'), isNotNull);
  });

  test('import drops image references missing from the backup', () async {
    final zipPath = path.join(tempDir.path, 'ghost.zip');
    await File(zipPath).writeAsBytes(await buildZip(data: {
      'version': '3.0',
      'settings': <String, dynamic>{},
      'notes': [
        {
          'id': 'ghost',
          'content': 'x',
          'imagePaths': ['missing.jpg'], // not present in the ZIP
          'createdAt': '2026-01-01T00:00:00.000Z',
          'nextReviewAt': '2026-02-01T00:00:00.000Z',
        },
      ],
    }));

    final result = await exportService.importFromZIP(zipPath);
    expect(result.success, isTrue);
    expect(storage.getNote('ghost')!.imagePaths, isEmpty);
  });
}