import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/note.dart';
import '../services/storage_service.dart';
import '../services/review_algorithm.dart';

final storageServiceProvider = Provider<StorageService>((ref) {
  throw Exception('StorageService must be initialized before use');
});

final notesProvider = StateNotifierProvider<NotesNotifier, NotesState>((ref) {
  return NotesNotifier(ref);
});

class NotesState {
  final List<Note> allNotes;
  final List<Note> dueNotes;
  final int todayReviewedCount;
  final bool isLoading;
  final List<String> allTags;

  const NotesState({
    this.allNotes = const [],
    this.dueNotes = const [],
    this.todayReviewedCount = 0,
    this.isLoading = false,
    this.allTags = const [],
  });

  NotesState copyWith({
    List<Note>? allNotes,
    List<Note>? dueNotes,
    int? todayReviewedCount,
    bool? isLoading,
    List<String>? allTags,
  }) {
    return NotesState(
      allNotes: allNotes ?? this.allNotes,
      dueNotes: dueNotes ?? this.dueNotes,
      todayReviewedCount: todayReviewedCount ?? this.todayReviewedCount,
      isLoading: isLoading ?? this.isLoading,
      allTags: allTags ?? this.allTags,
    );
  }
}

class NotesNotifier extends StateNotifier<NotesState> {
  final Ref ref;
  late StorageService _storage;

  NotesNotifier(this.ref) : super(const NotesState());

  void setStorage(StorageService storage) {
    _storage = storage;
    // Defer loading to avoid modifying provider state during widget build.
    Future.microtask(() async {
      await _loadNotes();
    });
  }

  Future<void> _loadNotes() async {
    state = state.copyWith(isLoading: true);
    try {
      await _loadNotesCore();
    } catch (e) {
      debugPrint('[NotesNotifier] _loadNotes ERROR: $e');
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  /// Shared loading logic used by [_loadNotes] and [refresh].
  Future<void> _loadNotesCore() async {
    final allNotes = _storage.getAllNotes();
    final dailyGoal = _storage.getDailyGoal();
    final calendarMode = _storage.isCalendarDayScheduling();
    final dueNotes = await _storage.getDueNotes(
      dailyGoal: dailyGoal,
      calendarMode: calendarMode,
    );
    final todayReviewedCount = _storage.getTodayReviewedCount();
    final allTags = _storage.getAllTags();

    state = state.copyWith(
      allNotes: allNotes,
      dueNotes: dueNotes,
      todayReviewedCount: todayReviewedCount,
      allTags: allTags,
    );
  }

  Future<void> addNote(Note note) async {
    await _storage.addNote(note);
    await _loadNotes();
  }

  Future<void> updateNote(Note note) async {
    await _storage.updateNote(note);
    await _loadNotes();
  }

  Future<void> deleteNote(String id) async {
    await _storage.deleteNote(id);
    await _loadNotes();
  }

  Future<void> rateAndReview(String noteId, int quality) async {
    final note = _storage.getNote(noteId);
    if (note == null) return;

    // Clamp once and use a single reference time so the stored history
    // record and the scheduling math stay consistent.
    final q = quality.clamp(1, 5);
    final growthMultiplier = _storage.getGrowthMultiplier();
    final useCalendarDay = _storage.isCalendarDayScheduling();
    final now = DateTime.now();
    final ratedNote = ReviewAlgorithm.rateNote(
      note,
      q,
      growthMultiplier: growthMultiplier,
      useCalendarDay: useCalendarDay,
      now: now,
    );

    // Record this review in history
    final record = ReviewRecord(at: now, quality: q);
    final historyWithRecord = List<ReviewRecord>.from(ratedNote.reviewHistory)
      ..add(record);
    final updatedNote = ratedNote.copyWith(reviewHistory: historyWithRecord);

    await _storage.updateNote(updatedNote);
    await _storage.incrementTodayReviewed();
    await _loadNotes();
  }

  Future<void> refresh() async {
    // 先设置加载状态
    state = state.copyWith(isLoading: true);
    try {
      await _loadNotesCore();
      // 确保转圈动画至少显示 800ms，使用户能够看到刷新效果
      await Future.delayed(const Duration(milliseconds: 800));
    } catch (e) {
      debugPrint('[NotesNotifier] refresh ERROR: $e');
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }
}
