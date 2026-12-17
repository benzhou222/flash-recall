import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/note.dart';
import '../providers/notes_provider.dart';
import '../services/image_service.dart';
import '../utils/theme.dart';
import '../widgets/image_full_screen_viewer.dart';
import 'package:intl/intl.dart';

class NoteDetailScreen extends ConsumerStatefulWidget {
  final Note note;

  const NoteDetailScreen({super.key, required this.note});

  @override
  ConsumerState<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends ConsumerState<NoteDetailScreen> {
  late TextEditingController _controller;
  late TextEditingController _tagController;
  late List<String> _imagePaths;
  late List<String> _tags;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.note.content);
    _tagController = TextEditingController();
    _imagePaths = List.from(widget.note.imagePaths);
    _tags = List.from(widget.note.tags);
  }

  @override
  void dispose() {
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

  Future<void> _toggleEdit() async {
    if (_isEditing) {
      // Save changes
      final updatedNote = widget.note.copyWith(
        content: _controller.text.trim(),
        imagePaths: List.from(_imagePaths),
        tags: List.from(_tags),
      );
      await ref.read(notesProvider.notifier).updateNote(updatedNote);

      if (mounted) {
        setState(() => _isEditing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已保存'),
            backgroundColor: AppTheme.successColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else {
      setState(() => _isEditing = true);
    }
  }

  bool _hasActualChanges() {
    return _controller.text.trim() != widget.note.content.trim() ||
        _listsDifferent(_imagePaths, widget.note.imagePaths) ||
        _listsDifferent(_tags, widget.note.tags);
  }

  bool _listsDifferent(List<String> a, List<String> b) {
    if (a.length != b.length) return true;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return true;
    }
    return false;
  }

  Future<void> _handleBackInEditMode() async {
    if (_hasActualChanges()) {
      // Has unsaved changes - show save/discard dialog
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('未保存的更改'),
          content: const Text('你有未保存的更改，如何处理？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'cancel'),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              style:
                  TextButton.styleFrom(foregroundColor: AppTheme.dangerColor),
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
        await _toggleEdit();
        if (mounted) Navigator.pop(context);
      } else if (choice == 'discard' && mounted) {
        Navigator.pop(context);
      }
    } else {
      // No actual changes - just exit edit mode without leaving the page
      setState(() => _isEditing = false);
    }
  }

  Future<void> _deleteNote() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认删除'),
        content: const Text('确定要删除这条笔记吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.dangerColor),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(notesProvider.notifier).deleteNote(widget.note.id);
      if (mounted) Navigator.pop(context);
    }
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

  void _removeImage(int index) {
    // Do NOT delete the file here: if the user discards the edit, the note
    // still references the image. StorageService.updateNote cleans up removed
    // image files when the edit is actually saved.
    setState(() {
      _imagePaths.removeAt(index);
    });
  }

  void _showAddImageOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('从相册选择'),
              onTap: () {
                Navigator.pop(context);
                _addImages();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('拍照'),
              onTap: () {
                Navigator.pop(context);
                _takePhoto();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    // Use local editable state for display to reflect unsaved/saved changes immediately
    final displayContent = _controller.text;
    final displayTags = _tags;
    final displayImages = _imagePaths;

    // Existing tags not yet selected on this note, shown only in edit mode
    final state = ref.watch(notesProvider);
    final existingTags =
        state.allTags.where((t) => !_tags.contains(t)).toList();

    // Get calendar mode for date formatting
    final storage = ref.watch(storageServiceProvider);
    final isCalendarMode = storage.isCalendarDayScheduling();
    final dateTimeFormat =
        DateFormat(isCalendarMode ? 'yyyy-MM-dd' : 'yyyy-MM-dd HH:mm');

    // Last review quality; show a dash when the note has never been reviewed
    // (0 is not a valid rating on the 1-5 scale).
    final lastQualityLabel = note.reviewHistory.isNotEmpty
        ? '${note.reviewHistory.last.quality}'
        : '—';

    return PopScope(
      canPop: !_isEditing,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isEditing) {
          _handleBackInEditMode();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('笔记详情'),
          leading: !_isEditing
              ? IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: _toggleEdit,
                  tooltip: '编辑',
                )
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: _handleBackInEditMode,
                  tooltip: '取消编辑',
                ),
          actions: [
            if (!_isEditing) ...[
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios),
                onPressed: () => Navigator.pop(context),
                tooltip: '返回',
              ),
            ] else ...[
              TextButton(onPressed: _toggleEdit, child: const Text('保存')),
            ],
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Meta Info
              Row(
                children: [
                  _MetaChip(
                    icon: Icons.calendar_today,
                    label: '创建: ${dateTimeFormat.format(note.createdAt)}',
                  ),
                  const SizedBox(width: 12),
                  _MetaChip(
                    icon: Icons.repeat,
                    label: '已复习 ${note.reviewCount} 次',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _MetaChip(
                    icon: Icons.schedule,
                    label: '下次: ${dateTimeFormat.format(note.nextReviewAt)}',
                  ),
                  const SizedBox(width: 12),
                  _MetaChip(
                    icon: Icons.analytics,
                    label: '最近质量: $lastQualityLabel',
                  ),
                ],
              ),
              const Divider(height: 32),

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
              if (_isEditing)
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
                    decoration: InputDecoration(
                      hintText: '编辑笔记内容...',
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.all(12),
                      alignLabelWithHint: true,
                    ),
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.6,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SelectableText(
                    displayContent,
                    style: TextStyle(
                      fontSize: 18,
                      height: 1.8,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),

              // Tags Section
              if (displayTags.isNotEmpty || _isEditing) ...[
                const SizedBox(height: 20),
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
                    if (_isEditing)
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
                // Tag input field (only in edit mode)
                if (_isEditing)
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
                if (displayTags.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: displayTags.asMap().entries.map((entry) {
                      return Chip(
                        label: Text(entry.value),
                        deleteIcon: _isEditing
                            ? const Icon(Icons.close, size: 18)
                            : null,
                        onDeleted:
                            _isEditing ? () => _removeTag(entry.key) : null,
                      );
                    }).toList(),
                  ),

                // Existing tag suggestions (only in edit mode)
                if (_isEditing && existingTags.isNotEmpty) ...[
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
              ],

              // Images Section
              const SizedBox(height: 20),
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
                  if (_isEditing) ...[
                    IconButton(
                      icon: Icon(
                        Icons.add_photo_alternate,
                        color: AppTheme.primaryColor,
                      ),
                      onPressed: _showAddImageOptions,
                      tooltip: '添加图片',
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),

              // Image Grid
              if (displayImages.isNotEmpty)
                _buildImageGrid()
              else if (!_isEditing)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      '暂无图片',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else if (_isEditing)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                      style: BorderStyle.solid,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_photo_alternate,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '点击右上按钮添加图片',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),

              // Review History Info
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '复习信息',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      note.lastReviewedAt != null
                          ? '上次复习: ${DateFormat('yyyy-MM-dd HH:mm').format(note.lastReviewedAt!)}'
                          : '尚未复习',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    // Review history with quality ratings
                    if (note.reviewHistory.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Text(
                        '复习记录 (${note.reviewHistory.length} 次)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...note.reviewHistory.map((record) {
                        final qualityLabel = _qualityToLabel(record.quality);
                        final qualityColor = _qualityToColor(record.quality);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Text(
                                DateFormat('yyyy-MM-dd HH:mm')
                                    .format(record.at),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: qualityColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  qualityLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: qualityColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),

              // Delete Button at bottom
              if (!_isEditing) ...[
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _deleteNote,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('删除笔记'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.dangerColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Map quality score (1-5) to Chinese label, using the same canonical
  /// mapping as the review screen (AppTheme.qualityLabels) so the same
  /// rating is never described with different words in different places.
  String _qualityToLabel(int quality) {
    if (quality < 1 || quality > 5) return '未知';
    return AppTheme.qualityLabels[quality - 1];
  }

  /// Map quality score (1-5) to color, consistent with the review screen
  /// (AppTheme.qualityColors).
  Color _qualityToColor(int quality) {
    if (quality < 1 || quality > 5) return Colors.grey;
    return AppTheme.qualityColors[quality - 1];
  }

  Widget _buildImageGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1,
      ),
      itemCount: _imagePaths.length,
      itemBuilder: (context, index) {
        final path = _imagePaths[index];
        return Stack(
          fit: StackFit.expand,
          children: [
            InkWell(
              onTap: () => _showImageFullScreen(index),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (ctx, err, st) => Container(
                    color: Colors.grey[200],
                    child: const Icon(
                      Icons.broken_image,
                      size: 40,
                      color: Colors.grey,
                    ),
                  ),
                ),
              ),
            ),
            if (_isEditing)
              Positioned(
                top: 4,
                right: 4,
                child: GestureDetector(
                  onTap: () => _removeImage(index),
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
      },
    );
  }

  void _showImageFullScreen(int index) {
    ImageFullScreenViewer.show(
      context,
      imagePaths: _imagePaths,
      initialIndex: index,
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon,
            size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
