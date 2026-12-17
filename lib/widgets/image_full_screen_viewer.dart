import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A unified full-screen image viewer supporting multi-image swipe and zoom.
/// Used consistently across the app for viewing images.
///
/// Gesture behavior:
/// - Single finger + zoomed out: horizontal swipe switches images
/// - Single finger + zoomed in: horizontal drag pans the image
/// - Two fingers: immediately handles zoom, PageView swipe is disabled
class ImageFullScreenViewer {
  const ImageFullScreenViewer._();

  /// Show a full-screen image viewer dialog.
  /// [imagePaths] - List of image file paths to display.
  /// [initialIndex] - The index of the image to show first (defaults to 0).
  static void show(
    BuildContext context, {
    required List<String> imagePaths,
    int initialIndex = 0,
  }) {
    if (imagePaths.isEmpty) return;

    showDialog(
      barrierDismissible: true,
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: _ImageFullScreenViewer(
          imagePaths: imagePaths,
          initialIndex: initialIndex.clamp(0, imagePaths.length - 1),
        ),
      ),
    );
  }
}

class _ImageFullScreenViewer extends StatefulWidget {
  final List<String> imagePaths;
  final int initialIndex;

  const _ImageFullScreenViewer({
    required this.imagePaths,
    required this.initialIndex,
  });

  @override
  State<_ImageFullScreenViewer> createState() => _ImageFullScreenViewerState();
}

class _ImageFullScreenViewerState extends State<_ImageFullScreenViewer> {
  late final PageController _pageController;
  final Map<int, TransformationController> _controllers = {};

  // Track active pointer count to resolve gesture conflicts.
  final ValueNotifier<int> _pointerCount = ValueNotifier<int>(0);

  // Track current zoom scale of the visible page.
  final ValueNotifier<double> _zoomScale = ValueNotifier<double>(1.0);

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pointerCount.dispose();
    _zoomScale.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TransformationController _controllerFor(int index) {
    _controllers[index] ??= TransformationController();
    return _controllers[index]!;
  }

  /// Extract scale factor from Matrix4 (uniform scale assumption).
  double _extractScale(Matrix4 matrix) {
    final a = matrix.storage[0];
    final b = matrix.storage[1];
    final c = matrix.storage[2];
    return math.sqrt(a * a + b * b + c * c);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.50),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white, size: 32),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      // Listener wraps the entire body to track pointer count.
      body: Listener(
        onPointerDown: (_) => _pointerCount.value++,
        onPointerUp: (_) =>
            _pointerCount.value = math.max(0, _pointerCount.value - 1),
        onPointerCancel: (_) =>
            _pointerCount.value = math.max(0, _pointerCount.value - 1),
        child: ListenableBuilder(
          listenable: _pointerCount,
          builder: (context, child) {
            // Disable PageView swipe when:
            // 1. 2+ fingers on screen (zoom gesture)
            // 2. Current page is zoomed in (pan gesture)
            final isMultiTouch = _pointerCount.value >= 2;
            final isZoomedIn = _zoomScale.value > 1.05;
            final shouldDisableSwipe = isMultiTouch || isZoomedIn;

            return PageView.builder(
              controller: _pageController,
              scrollDirection: Axis.horizontal,
              physics: shouldDisableSwipe
                  ? const NeverScrollableScrollPhysics()
                  : const AlwaysScrollableScrollPhysics(),
              onPageChanged: (page) {
                // Reset zoom when switching pages
                final controller = _controllerFor(page);
                controller.value = Matrix4.identity();
                _zoomScale.value = 1.0;
              },
              itemCount: widget.imagePaths.length,
              itemBuilder: (context, index) {
                final path = widget.imagePaths[index];
                final controller = _controllerFor(index);

                return InteractiveViewer(
                  transformationController: controller,
                  panEnabled: true,
                  boundaryMargin: const EdgeInsets.all(20),
                  minScale: 0.5,
                  maxScale: 4.0,
                  onInteractionUpdate: (_) {
                    final scale = _extractScale(controller.value);
                    // Only update zoomScale if this is the visible page
                    if (_pageController.page != null &&
                        (_pageController.page! - index).abs() < 0.5) {
                      _zoomScale.value = scale;
                    }
                  },
                  onInteractionEnd: (_) {
                    final scale = _extractScale(controller.value);
                    // Snap back to 1.0 if close enough
                    if ((scale - 1.0).abs() < 0.05) {
                      controller.value = Matrix4.identity();
                      if (_pageController.page != null &&
                          (_pageController.page! - index).abs() < 0.5) {
                        _zoomScale.value = 1.0;
                      }
                    } else {
                      // Update zoomScale to reflect final scale
                      if (_pageController.page != null &&
                          (_pageController.page! - index).abs() < 0.5) {
                        _zoomScale.value = scale;
                      }
                    }
                  },
                  child: Image.file(
                    File(path),
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, st) => const Center(
                      child: Icon(
                        Icons.broken_image,
                        size: 60,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
