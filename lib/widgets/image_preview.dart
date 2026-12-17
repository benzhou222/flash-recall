import 'dart:io';
import 'package:flutter/material.dart';
import 'image_full_screen_viewer.dart';

class ImagePreview extends StatelessWidget {
  final List<String> imagePaths;

  const ImagePreview({
    super.key,
    required this.imagePaths,
  });

  @override
  Widget build(BuildContext context) {
    if (imagePaths.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: imagePaths
            .asMap()
            .entries
            .map((entry) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => ImageFullScreenViewer.show(
                      context,
                      imagePaths: imagePaths,
                      initialIndex: entry.key,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(entry.value),
                        width: 120,
                        height: 120,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: 120,
                            height: 120,
                            color: Colors.grey[200],
                            child: const Icon(Icons.broken_image, size: 40),
                          );
                        },
                      ),
                    ),
                  ),
                ))
            .toList(),
      ),
    );
  }
}
