import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/note.dart';

class StorageService {
  static const String _notesBoxName = 'notes_box';
  static const String _settingsBoxName = 'settings_box';

  late Box<Note> _notesBox;
  late Box<dynamic> _settingsBox;

  /// Initialize Hive and open boxes.
  ///
  /// [path] overrides the Hive home directory (used by tests to inject a
  /// temporary directory instead of the platform app directory).
  Future<void> init({String? path}) async {
    if (path != null) {
      Hive.init(path);
    } else {
      await Hive.initFlutter();
    }

    // Register generated adapters (from note.g.dart, which is a part of
    // note.dart). NoteStatusAdapter (typeId 0) must stay registered even
    // though the app no longer writes the status field: Hive eagerly decodes
    // every stored field, so legacy notes would fail to decode without it.
    // The isAdapterRegistered guards keep init() safe to call repeatedly.
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(NoteStatusAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(ReviewRecordAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(NoteAdapter());
    }
    _notesBox = await Hive.openBox<Note>(_notesBoxName);
    _settingsBox = await Hive.openBox(_settingsBoxName);
  }

  // ========== Notes Operations ==========

  /// Add a new note
  Future<void> addNote(Note note) async {
    await _notesBox.put(note.id, note);
  }

  /// Safely delete image files from disk.
  /// Silently ignores files that don't exist or can't be deleted.
  Future<void> _deleteImageFiles(List<String> paths) async {
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Ignore errors (file may already be gone or inaccessible).
      }
    }
  }

  /// Update an existing note and clean up removed image files.
  Future<void> updateNote(Note note) async {
    // Persist first; only delete removed image files after the write
    // succeeds, so a failed write never leaves the note pointing at
    // files that no longer exist.
    final oldNote = _notesBox.get(note.id);
    await _notesBox.put(note.id, note);
    if (oldNote != null) {
      final removedPaths = oldNote.imagePaths.where(
        (p) => !note.imagePaths.contains(p),
      );
      if (removedPaths.isNotEmpty) {
        await _deleteImageFiles(removedPaths.toList());
      }
    }
  }

  /// Delete a note by ID and clean up its associated image files.
  Future<void> deleteNote(String id) async {
    // Remove the box entry first; only delete image files afterwards, so a
    // failed delete never leaves dangling image references behind.
    final note = _notesBox.get(id);
    await _notesBox.delete(id);
    if (note != null && note.imagePaths.isNotEmpty) {
      await _deleteImageFiles(note.imagePaths);
    }
  }

  /// Get all notes by iterating keys individually to handle corrupt entries gracefully
  List<Note> getAllNotes() {
    final notes = <Note>[];
    final corruptKeys = <dynamic>[];
    for (final key in _notesBox.keys) {
      try {
        final note = _notesBox.get(key);
        if (note is Note) {
          notes.add(note);
        } else {
          corruptKeys.add(key);
          debugPrint(
              '[StorageService] Corrupt entry at key $key: type=${note.runtimeType}');
        }
      } catch (e) {
        corruptKeys.add(key);
        debugPrint('[StorageService] Error reading key $key: $e');
      }
    }
    // Delete corrupt entries to prevent future issues
    for (final key in corruptKeys) {
      try {
        _notesBox.delete(key);
      } catch (_) {}
    }
    return notes;
  }

  /// Check if a note is due under the given scheduling mode.
  bool _isNoteDue(Note note, bool useCalendarDay) {
    if (useCalendarDay) {
      // Compare only dates - any note whose nextReviewAt date is today or earlier is due
      final nowDate = DateTime.now();
      final reviewDate = note.nextReviewAt;
      return reviewDate.year < nowDate.year ||
          (reviewDate.month < nowDate.month &&
              reviewDate.year == nowDate.year) ||
          (reviewDate.day <= nowDate.day &&
              reviewDate.month == nowDate.month &&
              reviewDate.year == nowDate.year);
    } else {
      // Precise 24h comparison
      final now = DateTime.now();
      return note.nextReviewAt.isBefore(now) ||
          note.nextReviewAt.isAtSameMomentAs(now);
    }
  }

  /// Get notes due for review.
  ///
  /// In 24-hour mode with [dailyGoal] set: candidates due within the next 24
  /// hours are collected; if there are more than [dailyGoal], the excess
  /// (strongest memories, i.e. highest totalQ) are delayed to an absolute
  /// `now + 24h` target and persisted, so repeated loads write the same value
  /// instead of compounding delays. Then returns all currently due notes.
  /// In calendar mode: returns all notes due today.
  Future<List<Note>> getDueNotes({
    int? dailyGoal,
    bool calendarMode = false,
  }) async {
    final allNotes = getAllNotes();
    final now = DateTime.now();
    final delayedIds = <String>{};

    // 24-hour mode: delay excess candidates first. Guard against a
    // non-positive goal (e.g. a hand-edited import) which would otherwise
    // delay every candidate and empty the due queue permanently.
    if (!calendarMode && dailyGoal != null && dailyGoal > 0) {
      final cutoff = now.add(const Duration(hours: 24));
      final candidates = allNotes.where((note) {
        return note.nextReviewAt.isBefore(cutoff);
      }).toList();

      if (candidates.length > dailyGoal) {
        // Sort by totalQ ascending (weakest first, strongest last)
        candidates.sort((a, b) => a.totalQ.compareTo(b.totalQ));

        // Delay the excess (strongest memory = highest totalQ = last in list).
        // The absolute target (cutoff) means concurrent loads at the same
        // instant persist the same value; repeated loads spaced in time
        // advance delayed notes proportionally (they stay ~24h ahead).
        final toDelay = candidates.sublist(dailyGoal);
        for (final note in toDelay) {
          delayedIds.add(note.id);
          await updateNote(
            note.copyWith(nextReviewAt: cutoff),
          );
        }
      }
    }

    // Return all currently due notes. Delayed notes are excluded explicitly:
    // the in-memory copies in allNotes still hold their pre-delay schedule.
    List<Note> dueNotes;
    if (calendarMode) {
      dueNotes = allNotes
          .where((note) => _isNoteDue(note, calendarMode))
          .toList();
    } else {
      dueNotes = allNotes.where((note) {
        return !delayedIds.contains(note.id) &&
            (note.nextReviewAt.isBefore(now) ||
                note.nextReviewAt.isAtSameMomentAs(now));
      }).toList();
    }

    // Sort by urgency (earliest due first) for display
    dueNotes.sort((a, b) => a.nextReviewAt.compareTo(b.nextReviewAt));

    return dueNotes;
  }

  /// Get a single note by ID
  Note? getNote(String id) {
    return _notesBox.get(id);
  }

  // ========== Settings Operations ==========

  /// Get daily review goal
  int getDailyGoal() {
    return _settingsBox.get('daily_goal', defaultValue: 20);
  }

  /// Set daily review goal
  Future<void> setDailyGoal(int goal) async {
    await _settingsBox.put('daily_goal', goal);
  }

  /// Get growth multiplier for interval calculation.
  /// Default: 2.0
  double getGrowthMultiplier() {
    return _settingsBox.get('growth_multiplier', defaultValue: 2.0);
  }

  /// Set growth multiplier.
  Future<void> setGrowthMultiplier(double value) async {
    await _settingsBox.put('growth_multiplier', value);
  }

  /// Check if dark mode is enabled.
  bool isDarkMode() {
    return _settingsBox.get('dark_mode', defaultValue: false);
  }

  /// Toggle dark mode setting.
  Future<void> setDarkMode(bool value) async {
    await _settingsBox.put('dark_mode', value);
  }

  /// Check if calendar day scheduling is enabled.
  /// When true, nextReviewAt is calculated at midnight of the target date instead of precise 24h offset.
  bool isCalendarDayScheduling() {
    return _settingsBox.get('calendar_day_scheduling', defaultValue: false);
  }

  /// Set calendar day scheduling mode.
  Future<void> setCalendarDayScheduling(bool value) async {
    await _settingsBox.put('calendar_day_scheduling', value);
  }

  /// Get the selected accent color index.
  /// Default is 0 (purple).
  int getAccentColorIndex() {
    return _settingsBox.get('accent_color_index', defaultValue: 0);
  }

  /// Set the selected accent color index.
  Future<void> setAccentColorIndex(int index) async {
    await _settingsBox.put('accent_color_index', index);
  }

  /// Get today's reviewed count
  int getTodayReviewedCount() {
    final today = DateTime.now();
    final key = 'reviewed_${today.year}_${today.month}_${today.day}';
    return _settingsBox.get(key, defaultValue: 0);
  }

  /// Increment today's reviewed count and prune stale daily counters.
  Future<void> incrementTodayReviewed() async {
    final today = DateTime.now();
    final key = 'reviewed_${today.year}_${today.month}_${today.day}';
    final current = _settingsBox.get(key, defaultValue: 0);
    await _settingsBox.put(key, current + 1);
    await _pruneOldReviewedKeys(today);
  }

  /// Remove daily counter keys older than 30 days so the settings box does
  /// not grow indefinitely.
  Future<void> _pruneOldReviewedKeys(DateTime today) async {
    final cutoff = today.subtract(const Duration(days: 30));
    final staleKeys = <String>[];
    for (final key in _settingsBox.keys.toList()) {
      if (key is! String || !key.startsWith('reviewed_')) continue;
      final parts = key.split('_');
      if (parts.length != 4) continue;
      final year = int.tryParse(parts[1]);
      final month = int.tryParse(parts[2]);
      final day = int.tryParse(parts[3]);
      if (year == null || month == null || day == null) continue;
      if (DateTime(year, month, day).isBefore(cutoff)) {
        staleKeys.add(key);
      }
    }
    for (final key in staleKeys) {
      await _settingsBox.delete(key);
    }
  }

  /// Get all unique tags across all notes, sorted alphabetically.
  List<String> getAllTags() {
    final tagSet = <String>{};
    for (final note in getAllNotes()) {
      tagSet.addAll(note.tags);
    }
    return tagSet.toList()..sort();
  }

  /// Get total notes count
  int getNotesCount() {
    return _notesBox.length;
  }

  /// Delete all notes and their image files from disk.
  Future<void> deleteAllNotesWithImages() async {
    final allPaths = <String>[];
    for (final note in getAllNotes()) {
      allPaths.addAll(note.imagePaths);
    }
    await _deleteImageFiles(allPaths);
    await _notesBox.clear();
  }
}