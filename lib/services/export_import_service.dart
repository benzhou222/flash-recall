import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../models/note.dart';
import 'storage_service.dart';

/// Result of an import operation
class ImportResult {
  final bool success;
  final int importedCount;
  final int updatedCount;
  final int skippedCount;
  final String? errorMessage;

  ImportResult({
    required this.success,
    this.importedCount = 0,
    this.updatedCount = 0,
    this.skippedCount = 0,
    this.errorMessage,
  });
}

/// Service handling export/import of notes and settings to/from ZIP backup files.
///
/// ZIP structure:
/// ```
/// backup.zip
/// ├── data.json          # Notes and settings (no image binaries)
/// └── images/
///     ├── note_001.jpg
///     ├── note_002.png
///     └── ...
/// ```
class ExportImportService {
  final StorageService storage;

  ExportImportService({required this.storage});

  // ========== EXPORT ==========

  /// Export all notes and settings to a ZIP file, streaming entries straight
  /// to disk so memory use stays flat regardless of the backup size.
  ///
  /// Images are added one at a time in STORE mode: they are already
  /// compressed formats, so recompressing them would only cost CPU and
  /// memory without meaningfully shrinking the archive.
  ///
  /// If [targetPath] is provided, saves to that exact path; otherwise saves
  /// to the default backups directory. Returns the path to the exported file.
  Future<String> exportToZIP({String? targetPath}) async {
    String filePath;
    if (targetPath != null && targetPath.isNotEmpty) {
      filePath = targetPath;
    } else {
      final directory = await getApplicationDocumentsDirectory();
      final backupsDir = Directory(path.join(directory.path, 'backups'));
      if (!await backupsDir.exists()) {
        await backupsDir.create(recursive: true);
      }

      final timestamp =
          DateTime.now().toString().replaceAll(':', '-').replaceAll(' ', '_');
      final fileName = 'flash_recall_backup_$timestamp.zip';
      filePath = path.join(backupsDir.path, fileName);
    }

    final notes = storage.getAllNotes();
    final dataBytes = utf8.encode(jsonEncode(_buildExportData(notes)));

    // create() only fails before any archive data is written (e.g. a missing
    // parent directory), so keeping it outside the try avoids closing an
    // encoder that was never initialized.
    final encoder = ZipFileEncoder();
    encoder.create(filePath);

    try {
      // Small text payload: deflate it in memory.
      encoder
          .addArchiveFile(ArchiveFile('data.json', dataBytes.length, dataBytes));

      // Stream every image individually; missing files are skipped.
      for (final note in notes) {
        for (final imagePath in note.imagePaths) {
          try {
            final file = File(imagePath);
            if (!await file.exists()) {
              debugPrint('Skipping missing image during export: $imagePath');
              continue;
            }
            await encoder.addFile(
              file,
              'images/${path.basename(imagePath)}',
              ZipFileEncoder.STORE,
            );
          } catch (e) {
            debugPrint('Error adding image $imagePath to backup: $e');
          }
        }
      }

      await encoder.close();
    } catch (e) {
      // Remove the half-written archive so a failed export leaves nothing
      // behind. Cleanup is best-effort and must never mask the original
      // error, which is rethrown at the end.
      try {
        await encoder.close();
      } catch (closeError) {
        debugPrint('Error closing ZIP encoder during cleanup: $closeError');
      }
      try {
        final partial = File(filePath);
        if (await partial.exists()) {
          await partial.delete();
        }
      } catch (deleteError) {
        debugPrint('Error removing partial export file: $deleteError');
      }
      rethrow;
    }

    return filePath;
  }

  /// Build the JSON payload (notes and settings) stored as data.json.
  Map<String, dynamic> _buildExportData(List<Note> notes) {
    final notesData = <Map<String, dynamic>>[];

    for (final note in notes) {
      notesData.add({
        'id': note.id,
        'content': note.content,
        'imagePaths': note.imagePaths.map((p) => path.basename(p)).toList(),
        'createdAt': note.createdAt.toIso8601String(),
        'lastReviewedAt': note.lastReviewedAt?.toIso8601String(),
        'nextReviewAt': note.nextReviewAt.toIso8601String(),
        'reviewCount': note.reviewCount,
        'stage': note.stage,
        'totalQ': note.totalQ,
        'tags': note.tags.map((t) => t.toString()).toList(),
        'reviewHistory': note.reviewHistory
            .map((r) => {
                  'at': r.at.toIso8601String(),
                  'quality': r.quality,
                })
            .toList(),
      });
    }

    return {
      'version': '3.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': {
        'dailyGoal': storage.getDailyGoal(),
        'growthMultiplier': storage.getGrowthMultiplier(),
        'darkMode': storage.isDarkMode(),
        'calendarDayScheduling': storage.isCalendarDayScheduling(),
        'accentColorIndex': storage.getAccentColorIndex(),
      },
      'notes': notesData,
    };
  }

  // ========== IMPORT ==========

  /// Import notes and settings from a ZIP backup file.
  /// [mergeMode] if true, merges with existing data; if false, replaces all data
  Future<ImportResult> importFromZIP(
    String filePath, {
    bool mergeMode = true,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return ImportResult(
          success: false,
          errorMessage: '文件不存在: $filePath',
        );
      }

      final zipBytes = await file.readAsBytes();

      // Decode ZIP
      final decoder = ZipDecoder();
      Archive archive;
      try {
        archive = decoder.decodeBytes(zipBytes);
      } catch (e) {
        return ImportResult(
          success: false,
          errorMessage: 'ZIP格式错误: $e',
        );
      }

      // Find data.json
      final dataFile = archive.files.firstWhere(
        (f) => f.name == 'data.json' && !f.name.endsWith('/'),
        orElse: () => throw Exception('备份文件中未找到 data.json'),
      );

      final jsonString = utf8.decode(dataFile.content);
      final Map<String, dynamic> data;
      try {
        data = jsonDecode(jsonString) as Map<String, dynamic>;
      } catch (e) {
        return ImportResult(
          success: false,
          errorMessage: 'JSON格式错误: $e',
        );
      }

      // Warn (but still proceed, leniently) on unrecognized backup versions.
      final version = data['version'];
      const knownVersions = {'1.0', '2.0', '3.0'};
      if (version is! String || !knownVersions.contains(version)) {
        debugPrint('Warning: Unknown backup version: $version');
      }

      var importedCount = 0;
      var updatedCount = 0;
      var skippedCount = 0;

      // Build image lookup from ZIP (filename -> bytes)
      final imageMap = <String, List<int>>{};
      for (final file in archive.files) {
        if (file.name.startsWith('images/') && !file.name.endsWith('/')) {
          imageMap[file.name.substring(7)] = file.content;
        }
      }

      // Import notes. Parse the entire payload BEFORE any destructive action
      // so a malformed backup never wipes existing data.
      var parseFailures = 0;
      final parsedNotes = <Note>[];
      final notesRaw = data['notes'];
      if (notesRaw != null) {
        if (notesRaw is! List) {
          return ImportResult(
            success: false,
            errorMessage: '备份文件中 notes 字段格式错误',
          );
        }
        for (final noteJson in notesRaw) {
          try {
            if (noteJson is! Map<String, dynamic>) {
              parseFailures++;
              continue;
            }
            parsedNotes.add(_noteFromJSON(noteJson));
          } catch (e) {
            debugPrint('Error parsing note during import: $e');
            parseFailures++;
          }
        }
      }
      skippedCount += parseFailures;

      // Replace mode: clear existing notes and their image files now that the
      // payload is known to be valid.
      if (!mergeMode) {
        await storage.deleteAllNotesWithImages();
      }

      for (final note in parsedNotes) {
        try {
          final existingNote = storage.getNote(note.id);

          // Decide first; only restore images for notes we will actually
          // write, so skipped notes never leave orphan files on disk.
          if (existingNote == null) {
            final restoredNote = await _restoreImagesFromZIP(note, imageMap);
            await storage.addNote(restoredNote);
            importedCount++;
          } else if (mergeMode && _isNoteNewer(note, existingNote)) {
            final restoredNote = await _restoreImagesFromZIP(note, imageMap);
            await storage.updateNote(restoredNote);
            updatedCount++;
          } else {
            skippedCount++;
          }
        } catch (e) {
          debugPrint('Error importing note: $e');
          skippedCount++;
        }
      }

      // Import settings (lenient parsing: any numeric representation is
      // accepted so hand-edited or older backups don't fail the whole import)
      final settingsRaw = data['settings'];
      if (settingsRaw is Map<String, dynamic>) {
        final dailyGoal = settingsRaw['dailyGoal'];
        if (dailyGoal is num) {
          await storage.setDailyGoal(dailyGoal.toInt());
        }
        final growthMultiplier = settingsRaw['growthMultiplier'];
        if (growthMultiplier is num) {
          await storage.setGrowthMultiplier(growthMultiplier.toDouble());
        }
        final calendarDayScheduling = settingsRaw['calendarDayScheduling'];
        if (calendarDayScheduling is bool) {
          await storage.setCalendarDayScheduling(calendarDayScheduling);
        }
        final accentColorIndex = settingsRaw['accentColorIndex'];
        if (accentColorIndex is num) {
          await storage.setAccentColorIndex(accentColorIndex.toInt());
        }
        // Note: darkMode is not imported to preserve user preference on current device
      }

      return ImportResult(
        success: true,
        importedCount: importedCount,
        updatedCount: updatedCount,
        skippedCount: skippedCount,
      );
    } catch (e) {
      debugPrint('Import error: $e');
      return ImportResult(
        success: false,
        errorMessage: '导入失败: $e',
      );
    }
  }

  /// Restore images from ZIP image map to app's images directory.
  /// Maps the basename image paths in the note to the restored local paths.
  /// Never returns null: image references that can't be restored are dropped
  /// from the returned note instead.
  Future<Note> _restoreImagesFromZIP(
    Note note,
    Map<String, List<int>> imageMap,
  ) async {
    if (note.imagePaths.isEmpty) {
      return note;
    }

    try {
      final directory = await getApplicationDocumentsDirectory();
      final imagesDir = Directory(path.join(directory.path, 'images'));
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }

      final newImagePaths = <String>[];

      for (final originalBasename in note.imagePaths) {
        // imagePaths stores basenames in v2.0+ format; for legacy v1.0 it may store full paths
        final lookupName = path.basename(originalBasename);
        final bytes = imageMap[lookupName];

        if (bytes == null) {
          debugPrint('Image not found in backup: $lookupName');
          continue;
        }

        try {
          // Extract extension from original name
          final extension = path.extension(lookupName).replaceAll('.', '');
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final random = math.Random().nextInt(1 << 20);
          final fileName = extension.isEmpty
              ? 'imported_${timestamp}_$random'
              : 'imported_${timestamp}_$random.$extension';
          final targetPath = path.join(imagesDir.path, fileName);

          await File(targetPath).writeAsBytes(bytes);
          newImagePaths.add(targetPath);
        } catch (e) {
          debugPrint('Error restoring image $lookupName: $e');
        }
      }

      // Drop image references that could not be restored (missing from the
      // backup or write failure) so the stored note never points at files
      // that don't exist.
      return note.copyWith(imagePaths: newImagePaths);
    } catch (e) {
      debugPrint('Error restoring images: $e');
      // On catastrophic failure no image can be restored; drop the
      // references instead of storing paths that don't exist.
      return note.copyWith(imagePaths: []);
    }
  }

  // ========== HELPERS ==========

  /// True when [imported] is the more recently touched of the two notes
  /// (used by merge mode to decide which version to keep).
  bool _isNoteNewer(Note imported, Note existing) {
    final importedLast = imported.lastReviewedAt ?? imported.createdAt;
    final existingLast = existing.lastReviewedAt ?? existing.createdAt;
    return importedLast.isAfter(existingLast);
  }

  Note _noteFromJSON(Map<String, dynamic> json) {
    // Safely parse tags - use toString() to handle non-string JSON values
    final tagsRaw = json['tags'];
    final tags = tagsRaw is List
        ? tagsRaw.map((e) => e.toString()).toList()
        : <String>[];

    // Safely parse imagePaths
    final imagePathsRaw = json['imagePaths'];
    final imagePaths = imagePathsRaw is List
        ? imagePathsRaw.map((e) => e.toString()).toList()
        : <String>[];

    // Parse review history
    final historyRaw = json['reviewHistory'];
    final reviewHistory = historyRaw is List
        ? historyRaw.map<ReviewRecord>((r) {
            final atStr = r['at'];
            return ReviewRecord(
              at: atStr != null
                  ? DateTime.parse(atStr as String)
                  : DateTime.now(),
              quality: (r['quality'] as num?)?.toInt() ?? 3,
            );
          }).toList()
        : <ReviewRecord>[];

    return Note(
      id: json['id'] as String,
      content: json['content'] as String,
      imagePaths: imagePaths,
      createdAt: DateTime.parse(json['createdAt'] as String),
      lastReviewedAt: json['lastReviewedAt'] != null
          ? DateTime.parse(json['lastReviewedAt'] as String)
          : null,
      nextReviewAt: DateTime.parse(json['nextReviewAt'] as String),
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      stage: (json['stage'] as num?)?.toInt() ?? 1,
      totalQ: (json['totalQ'] as num?)?.toInt() ?? 0,
      tags: tags,
      reviewHistory: reviewHistory,
    );
  }
}
