import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

class ImageService {
  /// Pick images from camera or gallery (mobile) or file picker (desktop)
  static Future<List<String>> pickImages() async {
    final List<String> copiedPaths = [];

    if (kIsWeb) return copiedPaths;

    // Mobile platforms use image_picker
    if (Platform.isAndroid || Platform.isIOS) {
      final picker = ImagePicker();
      final pickedFiles = await picker.pickMultiImage();

      for (final pickedFile in pickedFiles) {
        final copiedPath = await _copyToAppDirectory(pickedFile.path);
        if (copiedPath != null) {
          copiedPaths.add(copiedPath);
        }
      }
    }
    // Desktop platforms use file_picker
    else if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );

      if (result != null && result.files.isNotEmpty) {
        for (final file in result.files) {
          if (file.path != null) {
            final copiedPath = await _copyToAppDirectory(file.path!);
            if (copiedPath != null) {
              copiedPaths.add(copiedPath);
            }
          }
        }
      }
    }

    return copiedPaths;
  }

  /// Pick a single image from camera
  static Future<String?> pickFromCamera() async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.camera,
      );

      if (pickedFile != null) {
        return await _copyToAppDirectory(pickedFile.path);
      }
    }
    return null;
  }

  /// Copy selected image to app's documents directory to prevent loss.
  /// Returns null if the copy fails; the source path is never stored because
  /// it may live in a temp/cache location the OS can clean up later.
  static Future<String?> _copyToAppDirectory(String sourcePath) async {
    try {
      final directory = await getApplicationDocumentsDirectory();

      // Create images subdirectory
      final imagesDir = Directory(path.join(directory.path, 'images'));
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }

      // Generate unique filename: timestamp + random suffix avoids
      // same-millisecond collisions when copying several images quickly.
      final extension = path.extension(sourcePath).replaceAll('.', '');
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final random = math.Random().nextInt(1 << 20);
      final fileName = extension.isEmpty
          ? 'note_${timestamp}_$random'
          : 'note_${timestamp}_$random.$extension';
      final targetPath = path.join(imagesDir.path, fileName);

      final sourceFile = File(sourcePath);
      if (await sourceFile.exists()) {
        await sourceFile.copy(targetPath);
        return targetPath;
      }
    } catch (e) {
      debugPrint('Error copying image: $e');
    }
    return null;
  }

  /// Delete an image file
  static Future<void> deleteImage(String imagePath) async {
    try {
      final file = File(imagePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error deleting image: $e');
    }
  }
}
