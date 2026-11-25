import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindscroll/data/sqlite_library_repository.dart';
import 'package:mindscroll/models/note.dart';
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

  test(
    'PDF/AI set and attached questions survive a simulated restart',
    () async {
      final repo = SqliteLibraryRepository(databaseName: dbPath);
      await repo.insertFolder(
        const StudyFolder(id: 'biology', name: 'Biology'),
      );
      await repo.insertStudySet(
        const StudySet(
          id: 'pdf-set',
          title: 'Reviewed biology import',
          folderId: 'biology',
          source: StudySetSource.pdfAi,
          questions: [
            Question(
              id: 'pdf-mcq',
              category: 'Biology',
              prompt: 'Which organelle produces ATP?',
              options: [
                'Nucleus',
                'Mitochondrion',
                'Ribosome',
                'Golgi apparatus',
              ],
              correctIndex: 1,
              explanation:
                  'Mitochondria produce ATP through cellular respiration.',
            ),
            Question(
              id: 'pdf-tf',
              category: 'Biology',
              prompt: 'DNA is double-stranded.',
              type: QuestionType.trueFalse,
              options: ['True', 'False'],
              correctIndex: 0,
              explanation: 'DNA normally has two complementary strands.',
            ),
          ],
        ),
      );
      await repo.close();

      final reopened = SqliteLibraryRepository(databaseName: dbPath);
      final saved = (await reopened.loadStudySets()).singleWhere(
        (set) => set.id == 'pdf-set',
      );
      await reopened.close();

      expect(saved.source, StudySetSource.pdfAi);
      expect(saved.questions, hasLength(2));
      expect(saved.questions.map((question) => question.id), [
        'pdf-mcq',
        'pdf-tf',
      ]);

      final mcq = saved.questions[0];
      expect(mcq.type, QuestionType.mcq);
      expect(mcq.options, [
        'Nucleus',
        'Mitochondrion',
        'Ribosome',
        'Golgi apparatus',
      ]);
      expect(mcq.correctIndex, 1);
      expect(
        mcq.explanation,
        'Mitochondria produce ATP through cellular respiration.',
      );

      final trueFalse = saved.questions[1];
      expect(trueFalse.type, QuestionType.trueFalse);
      expect(trueFalse.options, ['True', 'False']);
      expect(trueFalse.correctIndex, 0);
      expect(
        trueFalse.explanation,
        'DNA normally has two complementary strands.',
      );
    },
  );

  test('True/False questions round-trip through SQLite', () async {
    final repo = SqliteLibraryRepository(databaseName: dbPath);
    await repo.insertQuestion(
      'l3-dart-basics',
      const Question(
        id: 'tf-1',
        category: 'General',
        prompt: 'Dart is statically typed.',
        type: QuestionType.trueFalse,
        options: ['True', 'False'],
        correctIndex: 0,
        explanation: '',
      ),
    );
    await repo.close();

    final reopened = SqliteLibraryRepository(databaseName: dbPath);
    final set = (await reopened.loadStudySets()).singleWhere(
      (s) => s.id == 'l3-dart-basics',
    );
    final question = set.questions.singleWhere((q) => q.id == 'tf-1');
    expect(question.type, QuestionType.trueFalse);
    expect(question.options, ['True', 'False']);
    expect(question.correctIndex, 0);
    await reopened.close();
  });

  test('v1 database migrates to v2, existing questions become MCQ', () async {
    // Build a v1 database by hand: the questions table has no type column.
    final v1 = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
          );
          await db.execute('''
            CREATE TABLE study_sets (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              folder_id TEXT NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
              source TEXT NOT NULL,
              last_reviewed TEXT NOT NULL,
              created_at INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE questions (
              id TEXT PRIMARY KEY,
              set_id TEXT NOT NULL REFERENCES study_sets(id) ON DELETE CASCADE,
              category TEXT NOT NULL,
              prompt TEXT NOT NULL,
              options_json TEXT NOT NULL,
              correct_index INTEGER NOT NULL,
              explanation TEXT NOT NULL,
              position INTEGER NOT NULL
            )
          ''');
          await db.insert('folders', {'id': 'f1', 'name': 'Folder'});
          await db.insert('study_sets', {
            'id': 's1',
            'title': 'Set',
            'folder_id': 'f1',
            'source': 'manual',
            'last_reviewed': 'Not reviewed yet',
            'created_at': 1,
          });
          await db.insert('questions', {
            'id': 'q1',
            'set_id': 's1',
            'category': 'General',
            'prompt': 'Legacy question',
            'options_json': '["A","B","C","D"]',
            'correct_index': 2,
            'explanation': '',
            'position': 0,
          });
        },
      ),
    );
    await v1.close();

    // Opening through the repository upgrades the schema in place.
    final repo = SqliteLibraryRepository(databaseName: dbPath);
    final sets = await repo.loadStudySets();
    final question = sets.single.questions.single;
    expect(question.prompt, 'Legacy question');
    expect(question.type, QuestionType.mcq);
    expect(question.correctIndex, 2);

    // T/F inserts work on the migrated table.
    await repo.insertQuestion(
      's1',
      const Question(
        id: 'q2',
        category: 'General',
        prompt: 'New T/F question',
        type: QuestionType.trueFalse,
        options: ['True', 'False'],
        correctIndex: 1,
        explanation: '',
      ),
    );
    final after = await repo.loadStudySets();
    expect(after.single.questions.length, 2);
    expect(after.single.questions.last.type, QuestionType.trueFalse);
    await repo.close();
  });

  test('Notes survive a simulated restart; edits bump updated_at', () async {
    final repo = SqliteLibraryRepository(databaseName: dbPath);
    final created = DateTime(2026, 11, 8, 10);
    await repo.insertNote(
      Note(
        id: 'n1',
        title: 'Week 6 recap',
        body: 'sqflite, migrations, repositories.',
        createdAt: created,
        updatedAt: created,
      ),
    );
    await repo.close();

    final reopened = SqliteLibraryRepository(databaseName: dbPath);
    var notes = await reopened.loadNotes();
    expect(notes.single.title, 'Week 6 recap');
    expect(notes.single.body, 'sqflite, migrations, repositories.');
    expect(notes.single.createdAt, created);

    final updated = notes.single.copyWith(
      body: 'Updated body.',
      updatedAt: created.add(const Duration(hours: 2)),
    );
    await reopened.updateNote(updated);
    await reopened.deleteNote('nonexistent'); // no-op, must not throw

    notes = await reopened.loadNotes();
    expect(notes.single.body, 'Updated body.');
    expect(notes.single.updatedAt, created.add(const Duration(hours: 2)));
    expect(notes.single.createdAt, created); // created_at untouched

    await reopened.deleteNote('n1');
    expect(await reopened.loadNotes(), isEmpty);
    await reopened.close();
  });

  test('v2 database migrates to v3 with a working notes table', () async {
    // Hand-build a v2 database: questions has the type column, no notes.
    final v2 = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
          );
          await db.execute('''
            CREATE TABLE study_sets (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              folder_id TEXT NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
              source TEXT NOT NULL,
              last_reviewed TEXT NOT NULL,
              created_at INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE questions (
              id TEXT PRIMARY KEY,
              set_id TEXT NOT NULL REFERENCES study_sets(id) ON DELETE CASCADE,
              category TEXT NOT NULL,
              prompt TEXT NOT NULL,
              type TEXT NOT NULL DEFAULT 'mcq',
              options_json TEXT NOT NULL,
              correct_index INTEGER NOT NULL,
              explanation TEXT NOT NULL,
              position INTEGER NOT NULL
            )
          ''');
        },
      ),
    );
    await v2.close();

    final repo = SqliteLibraryRepository(databaseName: dbPath);
    expect(await repo.loadNotes(), isEmpty);

    final now = DateTime.now();
    await repo.insertNote(
      Note(
        id: 'n1',
        title: 'Post-migration note',
        body: 'Works.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect((await repo.loadNotes()).single.title, 'Post-migration note');
    await repo.close();
  });

  test(
    'rich note and folder survive restart; folder delete sets null',
    () async {
      final repo = SqliteLibraryRepository(databaseName: dbPath);
      final now = DateTime(2026, 11, 8, 12);
      const delta =
          '[{"insert":"Bold","attributes":{"bold":true}},'
          '{"insert":" text\\n"}]';
      await repo.insertNote(
        Note(
          id: 'rich-note',
          title: 'Rich',
          body: 'Bold text',
          folderId: 'comp4521',
          contentJson: delta,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.close();

      final reopened = SqliteLibraryRepository(databaseName: dbPath);
      var note = (await reopened.loadNotes()).single;
      expect(note.folderId, 'comp4521');
      expect(note.contentJson, delta);
      expect(note.body, 'Bold text');

      await reopened.deleteFolder('comp4521');
      note = (await reopened.loadNotes()).single;
      expect(note.folderId, isNull);
      expect(note.contentJson, delta);
      await reopened.close();
    },
  );

  test('v3 notes migrate to v4 without losing plain-text content', () async {
    final v3 = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
          );
          await db.execute('''
            CREATE TABLE notes (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              body TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
          await db.insert('folders', {'id': 'legacy-folder', 'name': 'Legacy'});
          await db.insert('notes', {
            'id': 'legacy-note',
            'title': 'Legacy note',
            'body': 'Preserve this text',
            'created_at': 1000,
            'updated_at': 2000,
          });
        },
      ),
    );
    await v3.close();

    final repo = SqliteLibraryRepository(databaseName: dbPath);
    final note = (await repo.loadNotes()).single;
    expect(note.title, 'Legacy note');
    expect(note.body, 'Preserve this text');
    expect(note.folderId, isNull);
    expect(note.contentJson, isNull);
    expect(note.createdAt.millisecondsSinceEpoch, 1000);
    expect(note.updatedAt.millisecondsSinceEpoch, 2000);
    await repo.close();

    final migrated = await databaseFactory.openDatabase(dbPath);
    final columns = await migrated.rawQuery('PRAGMA table_info(notes)');
    expect(
      columns.map((column) => column['name']),
      containsAll(['folder_id', 'content_json']),
    );
    await migrated.close();
  });

  test('batch questions append in order and survive restart', () async {
    final repo = SqliteLibraryRepository(databaseName: dbPath);
    await repo.insertFolder(const StudyFolder(id: 'batch', name: 'Batch'));
    await repo.insertStudySet(
      const StudySet(
        id: 'batch-set',
        title: 'Original title',
        folderId: 'batch',
        source: StudySetSource.manual,
        questions: [
          Question(
            id: 'existing',
            category: 'General',
            prompt: 'Existing',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        ],
      ),
    );
    await repo.insertQuestions('batch-set', const [
      Question(
        id: 'new-1',
        category: 'General',
        prompt: 'First new',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 1,
        explanation: '',
      ),
      Question(
        id: 'new-2',
        category: 'General',
        prompt: 'Second new',
        options: ['A', 'B', 'C', 'D'],
        correctIndex: 2,
        explanation: '',
      ),
    ]);
    await repo.close();

    final reopened = SqliteLibraryRepository(databaseName: dbPath);
    final saved = (await reopened.loadStudySets()).singleWhere(
      (set) => set.id == 'batch-set',
    );
    expect(saved.questions.map((question) => question.id), [
      'existing',
      'new-1',
      'new-2',
    ]);
    expect(saved.title, 'Original title');
    expect(saved.source, StudySetSource.manual);
    await reopened.close();
  });

  test(
    'duplicate ID rolls back the whole batch and missing target writes nothing',
    () async {
      final repo = SqliteLibraryRepository(databaseName: dbPath);
      await repo.insertFolder(
        const StudyFolder(id: 'rollback', name: 'Rollback'),
      );
      await repo.insertStudySet(
        const StudySet(
          id: 'rollback-set',
          title: 'Keep unchanged',
          folderId: 'rollback',
          source: StudySetSource.manual,
          questions: [
            Question(
              id: 'existing',
              category: 'General',
              prompt: 'Existing',
              options: ['A', 'B', 'C', 'D'],
              correctIndex: 0,
              explanation: '',
            ),
          ],
        ),
      );

      expect(
        () => repo.insertQuestions('rollback-set', const [
          Question(
            id: 'would-be-new',
            category: 'General',
            prompt: 'Must roll back',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
          Question(
            id: 'existing',
            category: 'General',
            prompt: 'Duplicate',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        ]),
        throwsA(isA<DatabaseException>()),
      );
      expect(
        () => repo.insertQuestions('deleted-set', const [
          Question(
            id: 'orphan',
            category: 'General',
            prompt: 'Must not persist',
            options: ['A', 'B', 'C', 'D'],
            correctIndex: 0,
            explanation: '',
          ),
        ]),
        throwsA(isA<StateError>()),
      );

      final saved = (await repo.loadStudySets()).singleWhere(
        (set) => set.id == 'rollback-set',
      );
      expect(saved.questions.map((question) => question.id), ['existing']);
      expect(
        (await repo.loadStudySets()).any((set) => set.id == 'deleted-set'),
        isFalse,
      );
      await repo.close();
    },
  );

  test(
    'v3 database with existing v4 note columns opens without data loss',
    () async {
      final partiallyMigrated = await databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL)',
            );
            await db.execute('''
            CREATE TABLE notes (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              body TEXT NOT NULL,
              folder_id TEXT NULL REFERENCES folders(id) ON DELETE SET NULL,
              content_json TEXT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
            await db.insert('notes', {
              'id': 'partial-note',
              'title': 'Partial migration',
              'body': 'Keep this note',
              'folder_id': null,
              'content_json': null,
              'created_at': 1000,
              'updated_at': 2000,
            });
          },
        ),
      );
      await partiallyMigrated.close();

      final repo = SqliteLibraryRepository(databaseName: dbPath);
      final note = (await repo.loadNotes()).single;
      expect(note.id, 'partial-note');
      expect(note.body, 'Keep this note');
      expect(note.createdAt.millisecondsSinceEpoch, 1000);
      expect(note.updatedAt.millisecondsSinceEpoch, 2000);
      await repo.close();
    },
  );
}
