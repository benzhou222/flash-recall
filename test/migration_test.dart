import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:flash_recall/models/note.dart';

import 'legacy_adapter.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('migration_test');
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('legacy pre-v3 Hive data decodes intact with the new adapters',
      () async {
    Hive.init(tempDir.path);

    // Phase A: write data using the legacy (pre-v3) schema.
    // override: true keeps the test order-independent (the registry is shared
    // across tests in the same isolate).
    Hive.registerAdapter(LegacyNoteStatusAdapter(), override: true);
    Hive.registerAdapter(LegacyReviewRecordAdapter(), override: true);
    Hive.registerAdapter(LegacyNoteAdapter(), override: true);

    final legacyBox = await Hive.openBox<LegacyNote>('notes_box');
    await legacyBox.put(
      'note-1',
      LegacyNote(
        id: 'note-1',
        content: 'legacy content',
        imagePaths: ['img/a.jpg', 'img/b.png'],
        createdAt: DateTime.utc(2026, 1, 10, 8),
        lastReviewedAt: DateTime.utc(2026, 2, 1, 12),
        nextReviewAt: DateTime.utc(2026, 2, 4),
        reviewCount: 3,
        easeFactor: 2.1,
        interval: 7,
        status: 2, // reviewed
        tags: ['math', 'physics'],
        reviewHistory: [
          LegacyReviewRecord(at: DateTime.utc(2026, 1, 20), quality: 4),
          LegacyReviewRecord(at: DateTime.utc(2026, 2, 1), quality: 3),
          LegacyReviewRecord(at: DateTime.utc(2026, 2, 1), quality: 5),
        ],
        stage: 5,
        totalQ: 12,
      ),
    );
    await legacyBox.close();

    // Phase B: swap in the new adapters (override) and re-open the box.
    Hive.registerAdapter(NoteStatusAdapter(), override: true);
    Hive.registerAdapter(ReviewRecordAdapter(), override: true);
    Hive.registerAdapter(NoteAdapter(), override: true);

    final newBox = await Hive.openBox<Note>('notes_box');
    final note = newBox.get('note-1');

    // Every retained field must survive the schema change unchanged.
    expect(note, isNotNull);
    expect(note!.id, 'note-1');
    expect(note.content, 'legacy content');
    expect(note.imagePaths, ['img/a.jpg', 'img/b.png']);
    expect(note.createdAt, DateTime.utc(2026, 1, 10, 8));
    expect(note.lastReviewedAt, DateTime.utc(2026, 2, 1, 12));
    expect(note.nextReviewAt, DateTime.utc(2026, 2, 4));
    expect(note.reviewCount, 3);
    expect(note.tags, ['math', 'physics']);
    expect(note.stage, 5);
    expect(note.totalQ, 12);
    expect(note.reviewHistory.length, 3);
    expect(note.reviewHistory[0].at, DateTime.utc(2026, 1, 20));
    expect(note.reviewHistory[0].quality, 4);
    expect(note.reviewHistory[2].quality, 5);

    // The removed fields (easeFactor, interval, status) are simply dropped.
    // NoteStatusAdapter (typeId 0) must stay registered so legacy field 9
    // decodes instead of throwing (which would mark the note as corrupt).
  });

  test('notes written by the new schema re-read correctly', () async {
    Hive.init(tempDir.path);
    Hive.registerAdapter(NoteStatusAdapter(), override: true);
    Hive.registerAdapter(ReviewRecordAdapter(), override: true);
    Hive.registerAdapter(NoteAdapter(), override: true);

    final box = await Hive.openBox<Note>('notes_box');
    await box.put(
      'new-1',
      Note(
        id: 'new-1',
        content: 'fresh',
        createdAt: DateTime.utc(2026, 6, 1),
        stage: 7,
        totalQ: 20,
        tags: ['x'],
      ),
    );
    await box.close();

    final reopened = await Hive.openBox<Note>('notes_box');
    final note = reopened.get('new-1');
    expect(note, isNotNull);
    expect(note!.content, 'fresh');
    expect(note.stage, 7);
    expect(note.totalQ, 20);
    expect(note.tags, ['x']);
    expect(note.imagePaths, isEmpty);
    expect(note.nextReviewAt, DateTime.utc(2026, 6, 2));
  });
}