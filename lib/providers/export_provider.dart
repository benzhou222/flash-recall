import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/export_import_service.dart';

final exportImportServiceProvider = Provider<ExportImportService>((ref) {
  throw Exception('ExportImportService must be initialized before use');
});

/// State for export/import operations
class ExportState {
  final bool isExporting;
  final bool isImporting;
  final String? lastExportPath;
  final ImportResult? lastImportResult;
  final String? errorMessage;

  const ExportState({
    this.isExporting = false,
    this.isImporting = false,
    this.lastExportPath,
    this.lastImportResult,
    this.errorMessage,
  });

  ExportState copyWith({
    bool? isExporting,
    bool? isImporting,
    String? lastExportPath,
    ImportResult? lastImportResult,
    String? errorMessage,
  }) {
    return ExportState(
      isExporting: isExporting ?? this.isExporting,
      isImporting: isImporting ?? this.isImporting,
      lastExportPath: lastExportPath ?? this.lastExportPath,
      lastImportResult: lastImportResult ?? this.lastImportResult,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  /// Reset state to initial values
  ExportState reset() {
    return const ExportState();
  }
}

final exportProvider =
    StateNotifierProvider<ExportNotifier, ExportState>((ref) {
  return ExportNotifier(ref);
});

class ExportNotifier extends StateNotifier<ExportState> {
  final Ref ref;
  late ExportImportService _service;

  ExportNotifier(this.ref) : super(const ExportState()) {
    // Service will be set after initialization
  }

  void setService(ExportImportService service) {
    _service = service;
  }

  /// Export all notes and settings to a ZIP backup file, streaming straight
  /// to disk. If [targetPath] is provided, saves to that exact path;
  /// otherwise saves to the default backups directory.
  /// Returns the written file path, or null on failure.
  Future<String?> export({String? targetPath}) async {
    state = state.copyWith(isExporting: true, errorMessage: null);

    try {
      final filePath = await _service.exportToZIP(targetPath: targetPath);
      state = state.copyWith(
        isExporting: false,
        lastExportPath: filePath,
      );
      return filePath;
    } catch (e) {
      state = state.copyWith(
        isExporting: false,
        errorMessage: '导出失败: $e',
      );
      return null;
    }
  }

  /// Import notes and settings from a JSON file
  Future<ImportResult> importFromFile(String filePath,
      {bool mergeMode = true}) async {
    state = state.copyWith(isImporting: true, errorMessage: null);

    try {
      final result =
          await _service.importFromZIP(filePath, mergeMode: mergeMode);

      if (result.success) {
        state = state.copyWith(
          isImporting: false,
          lastImportResult: result,
        );
      } else {
        state = state.copyWith(
          isImporting: false,
          errorMessage: result.errorMessage,
        );
      }

      return result;
    } catch (e) {
      final errorResult = ImportResult(
        success: false,
        errorMessage: '导入失败: $e',
      );
      state = state.copyWith(
        isImporting: false,
        errorMessage: errorResult.errorMessage,
      );
      return errorResult;
    }
  }

  /// Set the last export path directly (used when FilePicker handles file writing).
  void setLastExportPath(String filePath) {
    state = state.copyWith(lastExportPath: filePath, isExporting: false);
  }

  /// Clear the current state (after showing results)
  void clearState() {
    state = const ExportState();
  }
}
