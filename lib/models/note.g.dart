// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'note.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ReviewRecordAdapter extends TypeAdapter<ReviewRecord> {
  @override
  final int typeId = 2;

  @override
  ReviewRecord read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ReviewRecord(
      at: fields[0] as DateTime,
      quality: fields[1] as int,
    );
  }

  @override
  void write(BinaryWriter writer, ReviewRecord obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.at)
      ..writeByte(1)
      ..write(obj.quality);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReviewRecordAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class NoteAdapter extends TypeAdapter<Note> {
  @override
  final int typeId = 1;

  @override
  Note read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Note(
      id: fields[0] as String,
      content: fields[1] as String,
      imagePaths: (fields[2] as List?)?.cast<String>(),
      createdAt: fields[3] as DateTime,
      lastReviewedAt: fields[4] as DateTime?,
      nextReviewAt: fields[5] as DateTime?,
      reviewCount: fields[6] as int?,
      tags: (fields[10] as List?)?.cast<String>(),
      reviewHistory: (fields[11] as List?)?.cast<ReviewRecord>(),
      stage: fields[12] as int?,
      totalQ: fields[13] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, Note obj) {
    writer
      ..writeByte(11)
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
      ..writeByte(10)
      ..write(obj.tags)
      ..writeByte(11)
      ..write(obj.reviewHistory)
      ..writeByte(12)
      ..write(obj.stage)
      ..writeByte(13)
      ..write(obj.totalQ);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NoteAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class NoteStatusAdapter extends TypeAdapter<NoteStatus> {
  @override
  final int typeId = 0;

  @override
  NoteStatus read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return NoteStatus.newNote;
      case 1:
        return NoteStatus.learning;
      case 2:
        return NoteStatus.reviewed;
      default:
        return NoteStatus.newNote;
    }
  }

  @override
  void write(BinaryWriter writer, NoteStatus obj) {
    switch (obj) {
      case NoteStatus.newNote:
        writer.writeByte(0);
        break;
      case NoteStatus.learning:
        writer.writeByte(1);
        break;
      case NoteStatus.reviewed:
        writer.writeByte(2);
        break;
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NoteStatusAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
