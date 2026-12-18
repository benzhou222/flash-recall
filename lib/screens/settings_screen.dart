import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../providers/notes_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/export_provider.dart';
import '../services/storage_service.dart';
import '../utils/theme.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  double _growthMultiplier = 2.0;
  int _dailyGoal = 20;
  bool _calendarDayScheduling = false;

  // FilePicker's mobile saveFile can only hand the whole archive to the
  // platform as bytes (Dart heap plus a second copy on the Java heap),
  // which OOM-crashes the app for large backups. Above this size the
  // export is stream-copied to the app's external storage directory
  // instead, where memory stays flat.
  static const int _mobileTransferLimitBytes = 64 * 1024 * 1024;

  StorageService get _storage => ref.read(storageServiceProvider);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final storage = _storage;
      setState(() {
        // Clamp to the slider ranges so an imported or hand-edited value
        // can never violate the Slider min/max contract (which asserts in
        // debug mode).
        _growthMultiplier = storage.getGrowthMultiplier().clamp(1.5, 2.5);
        _dailyGoal = storage.getDailyGoal().clamp(5, 100);
        _calendarDayScheduling = storage.isCalendarDayScheduling();
      });
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
  }

  Future<void> _saveGrowthMultiplier() async {
    await _storage.setGrowthMultiplier(_growthMultiplier);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('倍增系数已保存'),
          backgroundColor: AppTheme.successColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _saveDailyGoal() async {
    await _storage.setDailyGoal(_dailyGoal);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('每日复习目标已保存'),
          backgroundColor: AppTheme.successColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ========== Export/Import Methods ==========

  Future<void> _showExportDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导出备份'),
        content: const Text('将所有笔记和图片导出为 ZIP 备份文件？\n\n您可以选择自定义保存位置。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('继续'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // On mobile platforms, FilePicker.saveFile(bytes:) writes the file
    // automatically; on desktop platforms it only returns the chosen path.
    final isMobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;

    final now = DateTime.now();
    final timestamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final fileName = 'flash_recall_backup_$timestamp.zip';

    if (isMobile) {
      await _exportToMobile(fileName);
    } else {
      await _exportToDesktop(fileName);
    }
  }

  /// Mobile export. Small backups keep the "choose save location" flow;
  /// large ones bypass the in-memory byte transfer entirely and are
  /// stream-copied to the app's external storage directory instead.
  Future<void> _exportToMobile(String fileName) async {
    _showExportLoadingDialog();

    final tempPath = await ref.read(exportProvider.notifier).export();
    final errorMessage = ref.read(exportProvider).errorMessage;

    if (!mounted) return;

    if (tempPath == null) {
      // Dismiss the loading dialog before showing the error, otherwise the
      // non-dismissible spinner stays stacked on top of the error dialog.
      Navigator.of(context).pop();
      _showExportErrorDialog(errorMessage ?? '导出失败');
      return;
    }

    final tempFile = File(tempPath);
    final size = await tempFile.length();
    if (!mounted) return;

    if (size > _mobileTransferLimitBytes) {
      final savedPath =
          await _copyBackupToExternalStorage(tempFile.path, fileName);
      await _deleteFileQuietly(tempPath);

      if (!mounted) return;
      Navigator.of(context).pop();

      if (savedPath == null) {
        _showExportErrorDialog('备份导出失败：无法写入外部存储');
      } else {
        ref.read(exportProvider.notifier).setLastExportPath(savedPath);
        _showLargeBackupSavedDialog(savedPath, size);
      }
      return;
    }

    Navigator.of(context).pop();

    String? savedPath;
    try {
      final bytes = await tempFile.readAsBytes();
      savedPath = await FilePicker.platform.saveFile(
        dialogTitle: '选择备份保存位置',
        fileName: fileName,
        type: FileType.any,
        bytes: bytes,
      );
    } catch (e) {
      if (!mounted) return;
      _showExportErrorDialog('备份导出失败：$e');
      return;
    } finally {
      await _deleteFileQuietly(tempPath);
    }

    if (!mounted) return;
    if (savedPath != null) {
      ref.read(exportProvider.notifier).setLastExportPath(savedPath);
      _showExportSuccessDialog(savedPath);
    }
  }

  /// Streams [sourcePath] into the app's external storage directory in 64 KB
  /// chunks so memory stays flat regardless of the archive size. Returns the
  /// target path, or null on failure (a partial target is removed).
  Future<String?> _copyBackupToExternalStorage(
      String sourcePath, String fileName) async {
    String? targetPath;
    try {
      final externalDir = await getExternalStorageDirectory();
      if (externalDir == null) return null;

      final backupsDir = Directory(path.join(externalDir.path, 'backups'));
      if (!await backupsDir.exists()) {
        await backupsDir.create(recursive: true);
      }

      targetPath = path.join(backupsDir.path, fileName);
      final target = await File(targetPath).open(mode: FileMode.write);
      try {
        await for (final chunk in File(sourcePath).openRead()) {
          target.writeFromSync(chunk);
        }
      } finally {
        await target.close();
      }
      return targetPath;
    } catch (e) {
      debugPrint('Error copying backup to external storage: $e');
      if (targetPath != null) {
        await _deleteFileQuietly(targetPath);
      }
      return null;
    }
  }

  /// Desktop: FilePicker only returns the chosen path without writing, so
  /// stream the ZIP straight to that path. No in-memory copy at all.
  Future<void> _exportToDesktop(String fileName) async {
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: '选择备份保存位置',
      fileName: fileName,
      type: FileType.any,
    );

    if (savedPath == null || !mounted) return;

    _showExportLoadingDialog();

    final writtenPath =
        await ref.read(exportProvider.notifier).export(targetPath: savedPath);
    final errorMessage = ref.read(exportProvider).errorMessage;

    if (!mounted) return;
    Navigator.of(context).pop();

    if (writtenPath == null) {
      _showExportErrorDialog(errorMessage ?? '导出失败');
    } else {
      _showExportSuccessDialog(writtenPath);
    }
  }

  void _showExportLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(DesignTokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: DesignTokens.spaceMd),
                Text('正在打包备份文件，请稍候...'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showExportErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导出失败'),
        content: Text(message),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  void _showExportSuccessDialog(String savedPath) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导出成功'),
        content: Text('备份文件已保存：\n$savedPath'),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  void _showLargeBackupSavedDialog(String savedPath, int sizeBytes) {
    final sizeMb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导出成功'),
        content: Text(
          '备份文件较大（$sizeMb MB），已直接保存到应用外部存储，避免占用过多内存：\n\n$savedPath\n\n可通过数据线连接电脑访问该文件。',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteFileQuietly(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error deleting temporary export file: $e');
    }
  }

  Future<void> _showImportDialog() async {
    final confirmed = await showDialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入备份'),
        content: const Text('选择导入模式：\n\n合并模式：保留现有笔记，添加新笔记\n覆盖模式：清除所有数据后导入'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, 'merge'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
            ),
            child: const Text('合并导入'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, 'replace'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('覆盖导入'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed == null) return;

    // Pick file
    final pickResult = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );

    if (pickResult == null || pickResult.files.isEmpty) return;

    final filePath = pickResult.files.single.path;
    if (filePath == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('无法访问选中的文件'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // Show warning for replace mode
    if (confirmed == 'replace') {
      if (!mounted) return;
      final warnConfirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('警告'),
          content: const Text('覆盖模式将清除所有现有数据！此操作不可撤销。确定继续？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('确定覆盖'),
            ),
          ],
        ),
      );
      if (warnConfirmed != true || !mounted) return;
    }

    final mergeMode = (confirmed as String?) == 'merge';

    // Show loading dialog while importing
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(DesignTokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: DesignTokens.spaceMd),
                Text('正在导入备份，请稍候...'),
              ],
            ),
          ),
        ),
      ),
    );

    final importResult = await ref
        .read(exportProvider.notifier)
        .importFromFile(filePath, mergeMode: mergeMode);

    // Dismiss loading dialog
    if (mounted) {
      Navigator.of(context).pop();
    }

    if (!mounted) return;

    // Refresh notes after import
    await ref.read(notesProvider.notifier).refresh();

    // Reload setting values: the backup may have changed daily goal, growth
    // multiplier or accent color, and the UI should reflect the imported state.
    if (mounted) {
      _loadSettings();
      ref.read(accentColorProvider.notifier).reload();
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(importResult.success ? '导入成功' : '导入失败'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (importResult.success) ...[
              Text('新导入：${importResult.importedCount} 条笔记'),
              Text('已更新：${importResult.updatedCount} 条笔记'),
              if (importResult.skippedCount > 0)
                Text('已跳过：${importResult.skippedCount} 条笔记'),
            ] else ...[
              Text(importResult.errorMessage ?? '未知错误'),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ref.read(exportProvider.notifier).clearState();
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.spaceMd),
        children: [
          // Growth Multiplier Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.schedule, color: AppTheme.primaryColor),
                      const SizedBox(width: DesignTokens.spaceSm),
                      const Text(
                        '间隔倍增系数',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: DesignTokens.spaceSm),
                  const Text(
                    '控制复习间隔的增长速度。间隔公式：stage=1 时为 1 天，stage>=2 时为 倍增系数^(stage-1) 天。'
                    '建议范围 1.5~2.5，默认 2.0。',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: DesignTokens.spaceMd),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: _growthMultiplier,
                          min: 1.5,
                          max: 2.5,
                          divisions: 20,
                          label: _growthMultiplier.toStringAsFixed(1),
                          onChanged: (value) {
                            setState(() {
                              _growthMultiplier = value;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: DesignTokens.spaceSm),
                      Text(
                        _growthMultiplier.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  // Show interval examples
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '各阶段对应间隔（示例）：',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: DesignTokens.spaceXs),
                        Text(
                          'Stage 1: 1天 | Stage 2: ${_growthMultiplier.toStringAsFixed(1)}天 | Stage 3: ${(_growthMultiplier * _growthMultiplier).toStringAsFixed(1)}天 | Stage 4: ${(_growthMultiplier * _growthMultiplier * _growthMultiplier).toStringAsFixed(1)}天',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton.icon(
                      onPressed: _saveGrowthMultiplier,
                      icon: const Icon(Icons.check),
                      label: const Text('保存'),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceXl),

          // Daily Goal Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.flag, color: AppTheme.successColor),
                      const SizedBox(width: DesignTokens.spaceSm),
                      const Text(
                        '每日复习目标',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: DesignTokens.spaceSm),
                  const Text(
                    '设置每天希望完成的复习笔记数量。当到期笔记超过目标时，优先展示记忆较弱的笔记。',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: DesignTokens.spaceMd),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: _dailyGoal.toDouble(),
                          min: 5,
                          max: 100,
                          divisions: 19,
                          label: '$_dailyGoal',
                          onChanged: (value) {
                            setState(() {
                              _dailyGoal = value.round();
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: DesignTokens.spaceSm),
                      Text(
                        '$_dailyGoal',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton.icon(
                      onPressed: _saveDailyGoal,
                      icon: const Icon(Icons.check),
                      label: const Text('保存'),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceXl),

          // Dark Mode Toggle Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Row(
                children: [
                  Icon(Icons.dark_mode, color: AppTheme.primaryColor),
                  const SizedBox(width: DesignTokens.spaceSm),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '深色模式',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: DesignTokens.spaceXs),
                        Text(
                          '切换深色/浅色主题',
                          style: TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  Consumer(
                    builder: (context, ref, child) {
                      final isDark = ref.watch(themeModeProvider);
                      return Switch(
                        value: isDark,
                        onChanged: (_) =>
                            ref.read(themeModeProvider.notifier).toggleTheme(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceXl),

          // Calendar Day Scheduling Toggle Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Row(
                children: [
                  Icon(Icons.calendar_today, color: AppTheme.primaryColor),
                  const SizedBox(width: DesignTokens.spaceSm),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '日历日模式',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: DesignTokens.spaceXs),
                        Text(
                          '开启后，复习时间以日期为边界（次日零点到期），而非精确24小时',
                          style: TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  StatefulBuilder(
                    builder: (context, setInnerState) {
                      return Switch(
                        value: _calendarDayScheduling,
                        onChanged: (_) async {
                          // Capture the intended value before awaiting so
                          // rapid toggles can't persist the wrong state.
                          final target = !_calendarDayScheduling;
                          setInnerState(() {
                            _calendarDayScheduling = target;
                          });
                          await _storage.setCalendarDayScheduling(target);
                          // Recompute the due list under the new scheduling mode.
                          if (mounted) {
                            await ref
                                .read(notesProvider.notifier)
                                .refresh();
                          }
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceXl),

          // Accent Color Picker Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.palette, color: AppTheme.primaryColor),
                      const SizedBox(width: DesignTokens.spaceSm),
                      const Text(
                        '高亮色彩',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: DesignTokens.spaceSm),
                  const Text(
                    '选择应用的主题高亮色彩。',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: DesignTokens.spaceMd),
                  Consumer(
                    builder: (context, ref, child) {
                      final colorIndex = ref.watch(accentColorProvider);
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: List.generate(accentColors.length, (index) {
                          final isSelected = index == colorIndex;
                          return GestureDetector(
                            onTap: () => ref
                                .read(accentColorProvider.notifier)
                                .setColorIndex(index),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: accentColors[index],
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? Theme.of(context).colorScheme.onSurface
                                      : Colors.transparent,
                                  width: isSelected ? 3 : 0,
                                ),
                              ),
                              child: isSelected
                                  ? const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 24,
                                    )
                                  : null,
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceXl),

          // Export/Import Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.backup, color: AppTheme.primaryColor),
                      const SizedBox(width: DesignTokens.spaceSm),
                      const Text(
                        '数据备份与恢复',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: DesignTokens.spaceSm),
                    const Text(
                      '导出所有笔记和设置到 ZIP 备份文件（含图片），或从备份文件中恢复数据。',
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  const SizedBox(height: DesignTokens.spaceMd),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _showExportDialog(),
                          icon: const Icon(Icons.download),
                          label: const Text('导出备份'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _showImportDialog(),
                          icon: const Icon(Icons.upload),
                          label: const Text('导入备份'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceXl),

          // Algorithm Info Section
          Card(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: AppTheme.warningColor),
                      const SizedBox(width: DesignTokens.spaceSm),
                      const Text(
                        '算法说明',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '本应用使用阶段制间隔重复算法：\n\n'
                    '• 评分 1-5：完全忘记 / 模糊 / 部分记得 / 记得 / 非常牢固\n'
                    '• 阶段变化：新阶段 = max(1, 当前阶段 + 评分 - 3)\n'
                    '• 间隔计算：stage=1 时为1天，stage>=2 时为 倍增系数^(stage-1) 天\n'
                    '• 评分为3时阶段不变，评分>3时阶段上升，评分<3时阶段下降\n\n'
                    '倍增系数控制间隔增长速度，默认2.0表示每次阶段上升后间隔翻倍。'
                    '每日复习目标用于在到期笔记过多时优先展示记忆较弱的笔记。',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: DesignTokens.spaceMd),
        ],
      ),
    );
  }
}
