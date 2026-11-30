import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/controllers/library_controller.dart';
import 'package:mindscroll/data/library_repository.dart';
import 'package:mindscroll/data/sqlite_library_repository.dart';
import 'package:mindscroll/models/mastery.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _question = Question(
  id: 'q1',
  category: 'Signals',
  prompt: 'Question?',
  options: ['A', 'B', 'C', 'D'],
  correctIndex: 1,
  explanation: 'Because.',
);

void main() {
  test('mastery needs three attempts before a perfect score counts as 1.0', () {
    var stats = QuestionStats.empty;
    expect(stats.score, 0);

    stats = stats.record(correct: true, at: DateTime(2026, 11, 30));
    expect(stats.score, closeTo(1 / 3, 1e-9));

    stats = stats.record(correct: true, at: DateTime(2026, 11, 30));
    expect(stats.score, closeTo(2 / 3, 1e-9));

    stats = stats.record(correct: true, at: DateTime(2026, 11, 30));
    expect(stats.score, 1);

    stats = stats.record(correct: false, at: DateTime(2026, 11, 30));
    expect(stats.score, closeTo(3 / 4, 1e-9));
    expect(stats.attempts, 4);
    expect(stats.correct, 3);
  });

  test('mastery bands map to novice, intermediate, advanced and expert', () {
    expect(masteryBadgeFor(null), MasteryBadge.novice);
    expect(masteryBadgeFor(0), MasteryBadge.novice);
    expect(masteryBadgeFor(0.24), MasteryBadge.novice);
    expect(masteryBadgeFor(0.25), MasteryBadge.intermediate);
    expect(masteryBadgeFor(0.49), MasteryBadge.intermediate);
    expect(masteryBadgeFor(0.50), MasteryBadge.advanced);
    expect(masteryBadgeFor(0.74), MasteryBadge.advanced);
    expect(masteryBadgeFor(0.75), MasteryBadge.expert);
    expect(masteryBadgeFor(1), MasteryBadge.expert);
  });

  test(
    'points the controller at persisted stats and aggregates mastery',
    () async {
      final repository = InMemoryLibraryRepository(seed: false);
      final library = LibraryController(repository: repository);
      await library.load();
      await library.createFolder('Folder');
      final folderId = library.folders.single.id;
      await library.importStudySet(
        StudySet(
          id: 'draft',
          title: 'Mastery set',
          folderId: folderId,
          source: StudySetSource.manual,
          questions: const [
            Question(
              id: 'q1',
              category: 'C',
              prompt: 'P',
              options: ['A', 'B', 'C', 'D'],
              correctIndex: 0,
              explanation: '',
            ),
            Question(
              id: 'q2',
              category: 'C',
              prompt: 'P2',
              options: ['A', 'B', 'C', 'D'],
              correctIndex: 1,
              explanation: '',
            ),
          ],
        ),
      );

      await library.recordQuestionAttempt('q1', true);
      expect(library.statsForQuestion('q1').attempts, 1);
      expect(
        library.masteryForSet(library.studySets.single),
        closeTo(1 / 6, 1e-9),
      );
      expect(
        library.masteryForFolder(library.folders.single.id),
        closeTo(1 / 6, 1e-9),
      );
      expect(
        library.masteryForSet(
          const StudySet(
            id: 'unknown',
            title: 'Unknown',
            folderId: 'folder',
            source: StudySetSource.manual,
            questions: [
              Question(
                id: 'not-in-library',
                category: 'C',
                prompt: 'P',
                options: ['A', 'B'],
                correctIndex: 0,
                explanation: '',
              ),
            ],
          ),
        ),
        isNull,
      );

      final reopened = LibraryController(repository: repository);
      await reopened.load();
      expect(reopened.statsForQuestion('q1').attempts, 1);
      expect(reopened.statsForQuestion('q1').correct, 1);
    },
  );

  test('mastery survives a SQLite restart and a v4 database upgrades', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final path =
        '${Directory.systemTemp.path}/mindscroll_mastery_${DateTime.now().microsecondsSinceEpoch}.db';
    addTearDown(() async {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    });

    final repo = SqliteLibraryRepository(databaseName: path);
    await repo.insertFolder(const StudyFolder(id: 'f', name: 'Folder'));
    await repo.insertStudySet(
      const StudySet(
        id: 's',
        title: 'Set',
        folderId: 'f',
        source: StudySetSource.manual,
        questions: [_question],
      ),
    );
    await repo.recordQuestionAttempt(
      'q1',
      correct: true,
      at: DateTime(2026, 11, 30),
    );
    await repo.close();

    final reopened = SqliteLibraryRepository(databaseName: path);
    final stats = await reopened.loadQuestionStats();
    expect(stats['q1']!.attempts, 1);
    expect(stats['q1']!.correct, 1);
    await reopened.close();

    // Build a v4 database without question_stats and let the repository upgrade.
    final v4Path =
        '${Directory.systemTemp.path}/mindscroll_v4_${DateTime.now().microsecondsSinceEpoch}.db';
    addTearDown(() async {
      final file = File(v4Path);
      if (file.existsSync()) await file.delete();
    });
    final v4 = await databaseFactory.openDatabase(
      v4Path,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE study_sets (id TEXT PRIMARY KEY, title TEXT NOT NULL, '
            'folder_id TEXT NOT NULL REFERENCES folders(id) ON DELETE CASCADE, '
            'source TEXT NOT NULL, last_reviewed TEXT NOT NULL, created_at INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE questions (id TEXT PRIMARY KEY, set_id TEXT NOT NULL '
            'REFERENCES study_sets(id) ON DELETE CASCADE, category TEXT NOT NULL, '
            'prompt TEXT NOT NULL, type TEXT NOT NULL, options_json TEXT NOT NULL, '
            'correct_index INTEGER NOT NULL, explanation TEXT NOT NULL, '
            'position INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE notes (id TEXT PRIMARY KEY, title TEXT NOT NULL, '
            'body TEXT NOT NULL, folder_id TEXT NULL REFERENCES folders(id) ON DELETE SET NULL, '
            'content_json TEXT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
          );
          await db.insert('folders', {'id': 'f', 'name': 'Folder'});
          await db.insert('study_sets', {
            'id': 's',
            'title': 'Set',
            'folder_id': 'f',
            'source': 'manual',
            'last_reviewed': 'Not reviewed yet',
            'created_at': 1,
          });
          await db.insert('questions', {
            'id': 'q1',
            'set_id': 's',
            'category': 'Signals',
            'prompt': 'Question?',
            'type': 'mcq',
            'options_json': '["A","B","C","D"]',
            'correct_index': 1,
            'explanation': 'Because.',
            'position': 0,
          });
        },
      ),
    );
    await v4.close();

    final migrated = SqliteLibraryRepository(databaseName: v4Path);
    await migrated.recordQuestionAttempt(
      'q1',
      correct: false,
      at: DateTime(2026, 11, 30),
    );
    expect((await migrated.loadQuestionStats())['q1']!.attempts, 1);
    await migrated.close();
  });
}
