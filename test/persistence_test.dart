import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/data/sqlite_library_repository.dart';
import 'package:mindscroll/models/questions.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Persistence round-trip: writes through SqliteLibraryRepository must
/// survive closing and reopening the database (simulated app restart).
void main() {
  late String dbPath;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    dbPath =
        '${Directory.systemTemp.path}/mindscroll_test_${DateTime.now().microsecondsSinceEpoch}.db';
  });

  tearDown(() async {
    final file = File(dbPath);
    if (file.existsSync()) await file.delete();
  });

  test('seed content loads from a fresh database', () async {
    final repo = SqliteLibraryRepository(databaseName: dbPath);

    final folders = await repo.loadFolders();
    final sets = await repo.loadStudySets();

    expect(folders.length, 2);
    expect(sets.length, 5);
    // Most-recent-first ordering matches the original dashboard order.
    expect(sets.first.id, 'l3-dart-basics');
    // Questions are attached to their sets.
    expect(sets.first.questions.length, 3);
    expect(sets.first.questions.first.correctIndex, 1);

    await repo.close();
  });

  test('CRUD survives a simulated restart, folder delete cascades', () async {
    final repo = SqliteLibraryRepository(databaseName: dbPath);

    await repo.insertFolder(
      const StudyFolder(id: 'math', name: 'MATH1013 Calculus'),
    );
    await repo.insertStudySet(
      const StudySet(
        id: 'math-l1',
        title: 'Limits',
        folderId: 'math',
        source: StudySetSource.manual,
        questions: [],
      ),
    );
    await repo.insertQuestion(
      'math-l1',
      const Question(
        id: 'lim-1',
        category: 'Calculus',
        prompt: 'What is a limit?',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 2,
        explanation: 'Explanation text.',
      ),
    );
    await repo.updateStudySet(
      const StudySet(
        id: 'math-l1',
        title: 'Limits & Continuity',
        folderId: 'math',
        source: StudySetSource.manual,
        questions: [],
      ),
    );
    await repo.close();

    // "Restart": a brand-new repository over the same database file.
    final reopened = SqliteLibraryRepository(databaseName: dbPath);
    final folders = await reopened.loadFolders();
    final sets = await reopened.loadStudySets();

    expect(
      folders.any((f) => f.id == 'math' && f.name == 'MATH1013 Calculus'),
      isTrue,
    );
    final reloaded = sets.singleWhere((s) => s.id == 'math-l1');
    expect(reloaded.title, 'Limits & Continuity');
    expect(reloaded.questions.single.prompt, 'What is a limit?');
    expect(reloaded.questions.single.options, ['A', 'B', 'C', 'D']);

    // Question edit + delete round-trip.
    await reopened.updateQuestion(
      'math-l1',
      reloaded.questions.single.copyWith(prompt: 'What is a limit, really?'),
    );
    var afterEdit = (await reopened.loadStudySets()).singleWhere(
      (s) => s.id == 'math-l1',
    );
    expect(afterEdit.questions.single.prompt, 'What is a limit, really?');

    await reopened.deleteQuestion('lim-1');
    afterEdit = (await reopened.loadStudySets()).singleWhere(
      (s) => s.id == 'math-l1',
    );
    expect(afterEdit.questions, isEmpty);

    // Cascade: deleting a folder removes its sets (and their questions).
    await reopened.deleteFolder('comp4521');
    final afterCascade = await reopened.loadStudySets();
    expect(afterCascade.any((s) => s.folderId == 'comp4521'), isFalse);
    expect(
      (await reopened.loadFolders()).any((f) => f.id == 'comp4521'),
      isFalse,
    );

    await reopened.close();
  });
}
