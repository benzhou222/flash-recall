import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as path;

import 'package:flash_recall/models/note.dart';
import 'package:flash_recall/services/storage_service.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('storage_test');
    storage = StorageService();
    await storage.init(path: tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('due notes (24h mode)', () {
    test('returns overdue notes only', () async {
      final now = DateTime.now();
      await storage.addNote(Note(
        id: 'overdue',
        content: 'x',
        createdAt: now.subtract(const Duration(days: 2)),
        nextReviewAt: now.subtract(const Duration(hours: 1)),
      ));
      await storage.addNote(Note(
        id: 'future',
        content: 'y',
        createdAt: now,
        nextReviewAt: now.add(const Duration(hours: 5)),
      ));

      final due = await storage.getDueNotes();
      expect(due.map((n) => n.id).toList(), ['overdue']);
    });
  });

  group('due notes (calendar mode)', () {
    test('notes due today or earlier are due', () async {
      await storage.setCalendarDayScheduling(true);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await storage.addNote(Note(
        id: 'today',
        content: 'x',
        createdAt: today.subtract(const Duration(days: 2)),
        nextReviewAt: today,
      ));
      await storage.addNote(Note(
        id: 'tomorrow',
        content: 'y',
        createdAt: today,
        nextReviewAt: DateTime(now.year, now.month, now.day + 1),
      ));

      final due = await storage.getDueNotes(calendarMode: true);
      expect(due.map((n) => n.id).toList(), ['today']);
    });
  });

  group('daily goal cap (24h mode)', () {
    Future<void> seedSixOverdue() async {
      final now = DateTime.now();
      for (int i = 1; i <= 6; i++) {
        await storage.addNote(Note(
          id: 'n$i',
          content: 'x',
          createdAt: now.subtract(const Duration(days: 3)),
          nextReviewAt: now.subtract(Duration(hours: i)),
          totalQ: i,
        ));
      }
    }

    test('keeps the weakest notes and delays the strongest', () async {
      final now = DateTime.now();
      await seedSixOverdue();

      final due = await storage.getDueNotes(dailyGoal: 3);
      // Weakest 3 (totalQ 1-3) stay due; sorted by earliest due first.
      expect(due.map((n) => n.id).toList(), ['n3', 'n2', 'n1']);

      // Delayed notes are pushed to about now + 24h and are no longer due.
      for (final id in ['n4', 'n5', 'n6']) {
        final note = storage.getNote(id)!;
        expect(
          note.nextReviewAt.isAfter(now.add(const Duration(hours: 23))),
          isTrue,
          reason: '$id should be delayed to about now + 24h',
        );
      }
    });

    test('repeated loads do not shrink the due pool further', () async {
      final now = DateTime.now();
      await seedSixOverdue();

      await storage.getDueNotes(dailyGoal: 3);
      final due2 = await storage.getDueNotes(dailyGoal: 3);
      expect(due2.map((n) => n.id).toList(), ['n3', 'n2', 'n1']);

      // Delayed notes stay roughly a day ahead (no compounding shrink).
      for (final id in ['n4', 'n5', 'n6']) {
        final note = storage.getNote(id)!;
        expect(
          note.nextReviewAt.isAfter(now.add(const Duration(hours: 23))),
          isTrue,
        );
      }
    });
  });

  group('image cleanup', () {
    test('updateNote deletes image files removed from the note', () async {
      final kept = File(path.join(tempDir.path, 'kept.jpg'));
      final removed = File(path.join(tempDir.path, 'removed.jpg'));
      await kept.writeAsBytes([1, 2, 3]);
      await removed.writeAsBytes([4, 5, 6]);

      await storage.addNote(Note(
        id: 'img-note',
        content: 'x',
        createdAt: DateTime.now(),
        imagePaths: [kept.path, removed.path],
      ));

      final note = storage.getNote('img-note')!;
      await storage.updateNote(note.copyWith(imagePaths: [kept.path]));

      expect(await kept.exists(), isTrue);
      expect(await removed.exists(), isFalse);
    });

    test('deleteAllNotesWithImages removes notes and their image files',
        () async {
      final img = File(path.join(tempDir.path, 'img.jpg'));
      await img.writeAsBytes([1, 2, 3]);

      await storage.addNote(Note(
        id: 'a',
        content: 'x',
        createdAt: DateTime.now(),
        imagePaths: [img.path],
      ));
      await storage.addNote(Note(
        id: 'b',
        content: 'y',
        createdAt: DateTime.now(),
      ));

      await storage.deleteAllNotesWithImages();

      expect(storage.getNotesCount(), 0);
      expect(await img.exists(), isFalse);
    });
  });

  group('daily counters', () {
    test('incrementTodayReviewed prunes stale daily keys', () async {
      final settingsBox = await Hive.openBox('settings_box');
      await settingsBox.put('reviewed_2020_1_1', 5);

      await storage.incrementTodayReviewed();

      expect(settingsBox.get('reviewed_2020_1_1'), isNull);
      final today = DateTime.now();
      expect(
        settingsBox.get('reviewed_${today.year}_${today.month}_${today.day}'),
        1,
      );
    });
  });
}