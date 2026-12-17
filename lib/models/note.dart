import 'package:hive/hive.dart';

part 'note.g.dart';

/// Legacy status enum. The app no longer writes or reads this field on notes,
/// but the enum and its adapter (typeId 0) MUST stay registered: Hive eagerly
/// decodes every stored field, and legacy data contains field 9. Removing the
/// adapter registration would make legacy notes unreadable (and StorageService
/// would treat them as corrupt and delete them).
@HiveType(typeId: 0)
enum NoteStatus {
  @HiveField(0)
  newNote,
  @HiveField(1)
  learning,
  @HiveField(2)
  reviewed,
}

/// A single review record containing the timestamp and quality rating.
@HiveType(typeId: 2)
class ReviewRecord {
  @HiveField(0)
  DateTime at;

  @HiveField(1)
  int quality; // 1-5: 1=Completely forgotten, 5=Completely remembered

  ReviewRecord({required this.at, required this.quality});
}

@HiveType(typeId: 1)
class Note extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String content;

  @HiveField(2)
  List<String> imagePaths;

  @HiveField(3)
  DateTime createdAt;

  @HiveField(4)
  DateTime? lastReviewedAt;

  @HiveField(5)
  DateTime nextReviewAt;

  @HiveField(6)
  int reviewCount;

  // Field indexes 7-9 were used by legacy SM-2 fields (easeFactor, interval,
  // status). They are intentionally left empty so old data stays decodable.

  @HiveField(10)
  List<String> tags;

  @HiveField(11)
  List<ReviewRecord> reviewHistory;

  /// Stage (1-31), used by the stage-based scheduling algorithm.
  @HiveField(12)
  int stage;

  /// Accumulated quality score, used for daily-goal priority ordering.
  @HiveField(13)
  int totalQ;

  Note({
    required this.id,
    required this.content,
    List<String>? imagePaths,
    required this.createdAt,
    this.lastReviewedAt,
    DateTime? nextReviewAt,
    int? reviewCount,
    List<String>? tags,
    List<ReviewRecord>? reviewHistory,
    int? stage,
    int? totalQ,
  })  : imagePaths = imagePaths ?? [],
        nextReviewAt = nextReviewAt ?? createdAt.add(const Duration(days: 1)),
        reviewCount = reviewCount ?? 0,
        tags = tags ?? [],
        reviewHistory = reviewHistory ?? [],
        stage = stage ?? 1,
        totalQ = totalQ ?? 0;

  /// Check if this note is due for review
  bool get isDue => DateTime.now().isAfter(nextReviewAt);

  /// Copy with modifications
  Note copyWith({
    String? id,
    String? content,
    List<String>? imagePaths,
    DateTime? createdAt,
    DateTime? lastReviewedAt,
    DateTime? nextReviewAt,
    int? reviewCount,
    List<String>? tags,
    List<ReviewRecord>? reviewHistory,
    int? stage,
    int? totalQ,
  }) {
    return Note(
      id: id ?? this.id,
      content: content ?? this.content,
      imagePaths: imagePaths ?? this.imagePaths,
      createdAt: createdAt ?? this.createdAt,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      nextReviewAt: nextReviewAt ?? this.nextReviewAt,
      reviewCount: reviewCount ?? this.reviewCount,
      tags: tags ?? this.tags,
      reviewHistory: reviewHistory ?? this.reviewHistory,
      stage: stage ?? this.stage,
      totalQ: totalQ ?? this.totalQ,
    );
  }
}