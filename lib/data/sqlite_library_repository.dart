import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/mastery.dart';
import '../models/note.dart';
import '../models/questions.dart';
import 'library_repository.dart';
import 'seed_content.dart';

/// SQLite-backed [LibraryRepository] (offline-first local storage).
///
/// Schema v5: folders → study_sets → questions, with ON DELETE CASCADE so
/// deleting a folder removes its sets and their questions, plus rich-text
/// `notes` with optional folder assignment through nullable `folder_id`
/// (ON DELETE SET NULL) and Delta JSON in `content_json`. Question options are
/// stored as a JSON array string; `type` distinguishes MCQ from True/False
/// (added in v2, existing rows migrate to 'mcq'; notes table added in v3).
///
/// v5 adds `question_stats` for persisted mastery: attempts, correct answers
/// and the last attempt time, keyed by question and cascading with it.
///
/// [databaseName] defaults to the app database; pass `':memory:'` or a full
/// path in tests (with `sqflite_common_ffi` as the database factory).
class SqliteLibraryRepository implements LibraryRepository {
  SqliteLibraryRepository({this.databaseName = 'mindscroll.db'});

  /// Database file name, `':memory:'`, or a full path (tests).
  final String databaseName;
  Database? _db;

  Future<Database> _database() async {
    final existing = _db;
    if (existing != null) return existing;

    final String path;
    if (databaseName == ':memory:' ||
        databaseName.contains('/') ||
        databaseName.contains('\\')) {
      // In-memory database, or a full path (tests).
      path = databaseName;
    } else {
      path = '${await getDatabasesPath()}/$databaseName';
    }

    return _db = await openDatabase(
      path,
      version: 5,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // v2: question type (MCQ vs True/False). Existing rows are MCQ.
          await db.execute(
            "ALTER TABLE questions ADD COLUMN type TEXT NOT NULL DEFAULT 'mcq'",
          );
        }
        if (oldVersion < 3) {
          // v3: standalone notes.
          await db.execute(_notesTableSql);
        } else if (oldVersion < 4) {
          final columns = await db.rawQuery('PRAGMA table_info(notes)');
          final names = columns
              .map((column) => column['name'] as String)
              .toSet();
          if (!names.contains('folder_id')) {
            await db.execute(
              'ALTER TABLE notes ADD COLUMN folder_id TEXT NULL '
              'REFERENCES folders(id) ON DELETE SET NULL',
            );
          }
          if (!names.contains('content_json')) {
            await db.execute(
              'ALTER TABLE notes ADD COLUMN content_json TEXT NULL',
            );
          }
        }
        if (oldVersion < 5) {
          await db.execute(_questionStatsTableSql);
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE folders (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL
          )
        ''');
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
        await db.execute(_notesTableSql);
        await db.execute(_questionStatsTableSql);
        await _seed(db);
      },
    );
  }

  static const _questionStatsTableSql = '''
    CREATE TABLE question_stats (
      question_id TEXT PRIMARY KEY REFERENCES questions(id) ON DELETE CASCADE,
      attempts INTEGER NOT NULL,
      correct INTEGER NOT NULL,
      last_answered_at INTEGER NOT NULL
    )
  ''';

  static const _notesTableSql = '''
    CREATE TABLE notes (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      folder_id TEXT NULL REFERENCES folders(id) ON DELETE SET NULL,
      content_json TEXT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
  ''';

  /// First-launch seed: the sample content that used to live in
  /// QuizController as mock data. `created_at` decreases along the list so
  /// the most-recent-first ordering matches the original dashboard order.
  Future<void> _seed(Database db) async {
    const base = 1730000000000; // fixed epoch ms, deterministic seed order
    await db.transaction((txn) async {
      for (final folder in seedFolders) {
        await txn.insert('folders', {'id': folder.id, 'name': folder.name});
      }
      for (var i = 0; i < seedStudySets.length; i++) {
        final set = seedStudySets[i];
        await txn.insert('study_sets', {
          'id': set.id,
          'title': set.title,
          'folder_id': set.folderId,
          'source': set.source.name,
          'last_reviewed': set.lastReviewed,
          'created_at': base - i,
        });
        for (var j = 0; j < set.questions.length; j++) {
          await txn.insert(
            'questions',
            _questionRow(set.id, set.questions[j], j),
          );
        }
      }
    });
  }

  // ---- Reads ----

  @override
  Future<List<StudyFolder>> loadFolders() async {
    final db = await _database();
    final rows = await db.query('folders', orderBy: 'name COLLATE NOCASE');
    return [
      for (final row in rows)
        StudyFolder(id: row['id'] as String, name: row['name'] as String),
    ];
  }

  @override
  Future<List<StudySet>> loadStudySets() async {
    final db = await _database();
    final setRows = await db.query('study_sets', orderBy: 'created_at DESC');
    final questionRows = await db.query('questions', orderBy: 'position');

    final questionsBySet = <String, List<Question>>{};
    for (final row in questionRows) {
      final question = Question(
        id: row['id'] as String,
        category: row['category'] as String,
        prompt: row['prompt'] as String,
        type: QuestionType.values.byName(row['type'] as String),
        options: [
          for (final option
              in jsonDecode(row['options_json'] as String) as List)
            option as String,
        ],
        correctIndex: row['correct_index'] as int,
        explanation: row['explanation'] as String,
      );
      questionsBySet
          .putIfAbsent(row['set_id'] as String, () => [])
          .add(question);
    }

    return [
      for (final row in setRows)
        StudySet(
          id: row['id'] as String,
          title: row['title'] as String,
          folderId: row['folder_id'] as String,
          source: StudySetSource.values.byName(row['source'] as String),
          questions: questionsBySet[row['id']] ?? const [],
          lastReviewed: row['last_reviewed'] as String,
        ),
    ];
  }

  // ---- Folder writes ----

  @override
  Future<void> insertFolder(StudyFolder folder) async {
    final db = await _database();
    await db.insert('folders', {'id': folder.id, 'name': folder.name});
  }

  @override
  Future<void> updateFolder(StudyFolder folder) async {
    final db = await _database();
    await db.update(
      'folders',
      {'name': folder.name},
      where: 'id = ?',
      whereArgs: [folder.id],
    );
  }

  @override
  Future<void> deleteFolder(String folderId) async {
    final db = await _database();
    // ON DELETE CASCADE removes the folder's sets and their questions.
    await db.delete('folders', where: 'id = ?', whereArgs: [folderId]);
  }

  // ---- Study set writes ----

  @override
  Future<void> insertStudySet(StudySet studySet) async {
    final db = await _database();
    await db.transaction((txn) async {
      await txn.insert('study_sets', {
        'id': studySet.id,
        'title': studySet.title,
        'folder_id': studySet.folderId,
        'source': studySet.source.name,
        'last_reviewed': studySet.lastReviewed,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      for (var index = 0; index < studySet.questions.length; index++) {
        await txn.insert(
          'questions',
          _questionRow(studySet.id, studySet.questions[index], index),
        );
      }
    });
  }

  @override
  Future<void> updateStudySet(StudySet studySet) async {
    final db = await _database();
    await db.update(
      'study_sets',
      {
        'title': studySet.title,
        'folder_id': studySet.folderId,
        'last_reviewed': studySet.lastReviewed,
      },
      where: 'id = ?',
      whereArgs: [studySet.id],
    );
  }

  @override
  Future<void> deleteStudySet(String studySetId) async {
    final db = await _database();
    await db.delete('study_sets', where: 'id = ?', whereArgs: [studySetId]);
  }

  // ---- Question writes ----

  @override
  Future<void> insertQuestion(String studySetId, Question question) async {
    final db = await _database();
    final result = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM questions WHERE set_id = ?',
      [studySetId],
    );
    final position = result.first['next'] as int;
    await db.insert('questions', _questionRow(studySetId, question, position));
  }

  @override
  Future<void> insertQuestions(
    String studySetId,
    List<Question> questions,
  ) async {
    if (questions.isEmpty) return;
    final db = await _database();
    await db.transaction((txn) async {
      final target = await txn.query(
        'study_sets',
        columns: const ['id'],
        where: 'id = ?',
        whereArgs: [studySetId],
      );
      if (target.isEmpty) throw StateError('Study set not found');
      final result = await txn.rawQuery(
        'SELECT COALESCE(MAX(position), -1) + 1 AS next '
        'FROM questions WHERE set_id = ?',
        [studySetId],
      );
      final firstPosition = result.first['next'] as int;
      for (var index = 0; index < questions.length; index++) {
        await txn.insert(
          'questions',
          _questionRow(studySetId, questions[index], firstPosition + index),
        );
      }
    });
  }

  @override
  Future<void> updateQuestion(String studySetId, Question question) async {
    final db = await _database();
    await db.update(
      'questions',
      {
        'category': question.category,
        'prompt': question.prompt,
        'type': question.type.name,
        'options_json': jsonEncode(question.options),
        'correct_index': question.correctIndex,
        'explanation': question.explanation,
      },
      where: 'id = ?',
      whereArgs: [question.id],
    );
  }

  @override
  Future<void> deleteQuestion(String questionId) async {
    final db = await _database();
    await db.delete('questions', where: 'id = ?', whereArgs: [questionId]);
  }

  Map<String, Object?> _questionRow(
    String studySetId,
    Question question,
    int position,
  ) {
    return {
      'id': question.id,
      'set_id': studySetId,
      'category': question.category,
      'prompt': question.prompt,
      'type': question.type.name,
      'options_json': jsonEncode(question.options),
      'correct_index': question.correctIndex,
      'explanation': question.explanation,
      'position': position,
    };
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  // ---- Notes ----

  @override
  Future<List<Note>> loadNotes() async {
    final db = await _database();
    final rows = await db.query('notes', orderBy: 'updated_at DESC');
    return [for (final row in rows) _noteFromRow(row)];
  }

  @override
  Future<void> insertNote(Note note) async {
    final db = await _database();
    await db.insert('notes', _noteRow(note));
  }

  @override
  Future<void> updateNote(Note note) async {
    final db = await _database();
    await db.update(
      'notes',
      {
        'title': note.title,
        'body': note.body,
        'folder_id': note.folderId,
        'content_json': note.contentJson,
        'updated_at': note.updatedAt.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [note.id],
    );
  }

  @override
  Future<void> deleteNote(String noteId) async {
    final db = await _database();
    await db.delete('notes', where: 'id = ?', whereArgs: [noteId]);
  }

  @override
  Future<Map<String, QuestionStats>> loadQuestionStats() async {
    final db = await _database();
    final rows = await db.query('question_stats');
    return {
      for (final row in rows)
        row['question_id'] as String: QuestionStats(
          attempts: row['attempts'] as int,
          correct: row['correct'] as int,
          lastAnsweredAt: DateTime.fromMillisecondsSinceEpoch(
            row['last_answered_at'] as int,
          ),
        ),
    };
  }

  @override
  Future<void> recordQuestionAttempt(
    String questionId, {
    required bool correct,
    required DateTime at,
  }) async {
    final db = await _database();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'question_stats',
        where: 'question_id = ?',
        whereArgs: [questionId],
        limit: 1,
      );
      final attempts = existing.isEmpty ? 0 : existing.first['attempts'] as int;
      final previousCorrect = existing.isEmpty
          ? 0
          : existing.first['correct'] as int;
      final values = {
        'attempts': attempts + 1,
        'correct': previousCorrect + (correct ? 1 : 0),
        'last_answered_at': at.millisecondsSinceEpoch,
      };
      if (existing.isEmpty) {
        await txn.insert('question_stats', {
          'question_id': questionId,
          ...values,
        });
      } else {
        await txn.update(
          'question_stats',
          values,
          where: 'question_id = ?',
          whereArgs: [questionId],
        );
      }
    });
  }

  Map<String, Object?> _noteRow(Note note) => {
    'id': note.id,
    'title': note.title,
    'body': note.body,
    'folder_id': note.folderId,
    'content_json': note.contentJson,
    'created_at': note.createdAt.millisecondsSinceEpoch,
    'updated_at': note.updatedAt.millisecondsSinceEpoch,
  };

  Note _noteFromRow(Map<String, Object?> row) => Note(
    id: row['id'] as String,
    title: row['title'] as String,
    body: row['body'] as String,
    folderId: row['folder_id'] as String?,
    contentJson: row['content_json'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
  );
}
