import 'package:hive/hive.dart';

/// Legacy (pre-v3) note schema used only by migration tests to simulate data
/// written by older app versions. Field indices must match the historical
/// layout exactly, including the removed easeFactor/interval/status fields at
/// indexes 7-9 and the status enum written through typeId 0.
class LegacyNote {
  final String id;
  final String content;
  final List<String> imagePaths;
  final DateTime createdAt;
  final DateTime? lastReviewedAt;
  final DateTime nextReviewAt;
  final int reviewCount;
  final double easeFactor;
  final double interval;
  final int status;
  final List<String> tags;
  final List<LegacyReviewRecord> reviewHistory;
  final int stage;
  final int totalQ;

  LegacyNote({
    required this.id,
    required this.content,
    required this.imagePaths,
    required this.createdAt,
    this.lastReviewedAt,
    required this.nextReviewAt,
    required this.reviewCount,
    required this.easeFactor,
    required this.interval,
    required this.status,
    required this.tags,
    required this.reviewHistory,
    required this.stage,
    required this.totalQ,
  });
}

/// Legacy status enum mirror (typeId 0). Serialized identically to the real
/// historical NoteStatusAdapter: a single index byte per value.
class LegacyNoteStatus {
  final int index;

  LegacyNoteStatus(this.index);
}

class LegacyNoteStatusAdapter extends TypeAdapter<LegacyNoteStatus> {
  @override
  final int typeId = 0;

  @override
  LegacyNoteStatus read(BinaryReader reader) =>
      LegacyNoteStatus(reader.readByte());

  @override
  void write(BinaryWriter writer, LegacyNoteStatus obj) =>
      writer.writeByte(obj.index);
}

/// Legacy review record (typeId 2), same binary layout as ReviewRecord.
class LegacyReviewRecord {
  final DateTime at;
  final int quality;

  LegacyReviewRecord({required this.at, required this.quality});
}

class LegacyReviewRecordAdapter extends TypeAdapter<LegacyReviewRecord> {
  @override
  final int typeId = 2;

  @override
  LegacyReviewRecord read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LegacyReviewRecord(
      at: fields[0] as DateTime,
      quality: fields[1] as int,
    );
  }

  @override
  void write(BinaryWriter writer, LegacyReviewRecord obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.at)
      ..writeByte(1)
      ..write(obj.quality);
  }
}

class LegacyNoteAdapter extends TypeAdapter<LegacyNote> {
  @override
  final int typeId = 1;

  @override
  LegacyNote read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LegacyNote(
      id: fields[0] as String,
      content: fields[1] as String,
      imagePaths: (fields[2] as List?)?.cast<String>() ?? [],
      createdAt: fields[3] as DateTime,
      lastReviewedAt: fields[4] as DateTime?,
      nextReviewAt: fields[5] as DateTime,
      reviewCount: fields[6] as int? ?? 0,
      easeFactor: fields[7] as double? ?? 2.5,
      interval: fields[8] as double? ?? 0,
      status: (fields[9] as LegacyNoteStatus?)?.index ?? 0,
      tags: (fields[10] as List?)?.cast<String>() ?? [],
      reviewHistory:
          (fields[11] as List?)?.cast<LegacyReviewRecord>() ?? [],
      stage: fields[12] as int? ?? 1,
      totalQ: fields[13] as int? ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, LegacyNote obj) {
    writer
      ..writeByte(14)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.content)
      ..writeByte(2)
      ..write(obj.imagePaths)
      ..writeByte(3)
      ..write(obj.createdAt)
      ..writeByte(4)
      ..write(obj.lastReviewedAt)
      ..writeByte(5)
      ..write(obj.nextReviewAt)
      ..writeByte(6)
      ..write(obj.reviewCount)
      ..writeByte(7)
      ..write(obj.easeFactor)
      ..writeByte(8)
      ..write(obj.interval)
      ..writeByte(9)
      ..write(LegacyNoteStatus(obj.status))
      ..writeByte(10)
      ..write(obj.tags)
      ..writeByte(11)
      ..write(obj.reviewHistory)
      ..writeByte(12)
      ..write(obj.stage)
      ..writeByte(13)
      ..write(obj.totalQ);
  }
}