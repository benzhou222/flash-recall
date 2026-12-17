import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/note.dart';
import '../providers/notes_provider.dart';
import '../services/image_service.dart';
import '../utils/theme.dart';
import '../widgets/image_full_screen_viewer.dart';

class CreateNoteScreen extends ConsumerStatefulWidget {
  const CreateNoteScreen({super.key});

  @override
  ConsumerState<CreateNoteScreen> createState() => _CreateNoteScreenState();
}

class _CreateNoteScreenState extends ConsumerState<CreateNoteScreen> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _tagController = TextEditingController();
  final List<String> _imagePaths = [];
  final List<String> _tags = [];
  bool _isSaving = false;

  /// True when there is unsaved content (text, images or tags). Used to
  /// decide whether leaving the screen needs a discard confirmation.
  bool get _hasContent =>
      _controller.text.trim().isNotEmpty ||
      _imagePaths.isNotEmpty ||
      _tags.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _addTag() {
    final tag = _tagController.text.trim();
    if (tag.isNotEmpty && !_tags.contains(tag)) {
      setState(() {
        _tags.add(tag);
        _tagController.clear();
      });
    }
  }

  /// Add a tag from existing tag suggestions.
  void _addTagFromSuggestion(String tag) {
    if (!_tags.contains(tag)) {
      setState(() {
        _tags.add(tag);
      });
    }
  }

  void _removeTag(int index) {
    setState(() {
      _tags.removeAt(index);
    });
  }

  Future<void> _addImages() async {
    final paths = await ImageService.pickImages();
    if (paths.isNotEmpty && mounted) {
      setState(() {
        _imagePaths.addAll(paths);
      });
    }
  }

  Future<void> _takePhoto() async {
    final path = await ImageService.pickFromCamera();
    if (path != null && mounted) {
      setState(() {
        _imagePaths.add(path);
      });
    }
  }

  Future<void> _removeImage(int index) async {
    // Don't allow removing an image while a save is in flight: the save may
    // already be persisting a reference to this file.
    if (_isSaving) return;
    final imagePath = _imagePaths[index];
    setState(() {
      _imagePaths.removeAt(index);
    });
    await ImageService.deleteImage(imagePath);
  }

  Future<void> _confirmDiscard() async {
    // Ignore discard prompts while a save is in flight.
    if (_isSaving) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('未保存的更改'),
        content: const Text('当前有未保存的内容，如何处理？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'cancel'),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            style: TextButton.styleFrom(foregroundColor: AppTheme.dangerColor),
            child: const Text('放弃'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'save'),
            child: const Text('保存'),
          ),
        ],
      ),
    );

    if (choice == 'save' && mounted) {
      await _saveNote();
    } else if (choice == 'discard' && mounted) {
      // Clean up image files copied for this note so they don't leak on disk.
      for (final imagePath in _imagePaths) {
        await ImageService.deleteImage(imagePath);
      }
      if (!mounted) return;
      Navigator.pop(context);
    }
  }

  Future<void> _saveNote() async {
    // Guard against a second concurrent save (e.g. via the X button or the
    // discard dialog while one save is already in flight), which would
    // persist the same content twice with different UUIDs.
    if (_isSaving) return;
    if (_controller.text.trim().isEmpty && _imagePaths.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        const SnackBar(
          content: Text('请输入内容或添加图片'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final note = Note(
      id: const Uuid().v4(),
      content: _controller.text.trim(),
      imagePaths: List.from(_imagePaths),
      createdAt: DateTime.now(),
      tags: List.from(_tags),
    );

    var saved = false;
    try {
      await ref.read(notesProvider.notifier).addNote(note);
      saved = true;
    } catch (e) {
      debugPrint('[_saveNote] Error saving note: $e');
    }

    if (!mounted) return;

    setState(() => _isSaving = false);

    if (saved) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('笔记已保存，将在明天提醒复习'),
          backgroundColor: AppTheme.successColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('保存失败，请重试'),
          backgroundColor: AppTheme.dangerColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notesProvider);
    // Filter out tags already selected for this note
    final existingTags =
        state.allTags.where((t) => !_tags.contains(t)).toList();

    return PopScope(
      canPop: !_hasContent,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _hasContent) {
          _confirmDiscard();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('新建笔记'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () {
              if (_hasContent) {
                _confirmDiscard();
              } else {
                Navigator.pop(context);
              }
            },
            tooltip: '取消',
          ),
          actions: [
            if (_isSaving)
              const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(onPressed: _saveNote, child: const Text('保存')),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Content Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '内容',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                    width: 1.5,
                  ),
                ),
                padding: const EdgeInsets.all(4),
                child: TextField(
                  controller: _controller,
                  maxLines: null,
                  minLines: 8,
                  decoration: const InputDecoration(
                    hintText: '记录今天学到的重点、难点...',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(12),
                    alignLabelWithHint: true,
                  ),
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.6,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Tags Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '标签',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.add_circle,
                      color: AppTheme.primaryColor,
                    ),
                    onPressed: _addTag,
                    tooltip: '添加标签',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _tagController,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: '输入标签后点击添加',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onSubmitted: (_) => _addTag(),
                ),
              ),

              if (_tags.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _tags.asMap().entries.map((entry) {
                    return Chip(
                      label: Text(entry.value),
                      deleteIcon: const Icon(Icons.close, size: 18),
                      onDeleted: () => _removeTag(entry.key),
                    );
                  }).toList(),
                ),

              // Existing tag suggestions
              if (existingTags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '已有标签',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: existingTags.map((tag) {
                    return ActionChip(
                      label: Text(tag, style: const TextStyle(fontSize: 12)),
                      onPressed: () => _addTagFromSuggestion(tag),
                      avatar: const Icon(Icons.add, size: 14),
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 20),

              // Image Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '图片',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Image Grid
              if (_imagePaths.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _imagePaths.asMap().entries.map((entry) {
                    return Stack(
                      children: [
                        InkWell(
                          onTap: () => ImageFullScreenViewer.show(
                            context,
                            imagePaths: _imagePaths,
                            initialIndex: entry.key,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(entry.value),
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 4,
                          top: 4,
                          child: GestureDetector(
                            onTap: () => _removeImage(entry.key),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),

              const SizedBox(height: 12),

              // Add Image Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addImages,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('从相册选择'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  if (Platform.isAndroid || Platform.isIOS) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _takePhoto,
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('拍照'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
